import 'dart:io';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;

import '../config.dart';

/// Backs up the already-encrypted vault files to the user's own Google Drive.
///
/// Uses Drive's hidden "app data" folder: the files don't clutter the user's
/// Drive, only this app can see them, and they still count against the user's
/// own storage (so it costs you nothing to run).
class DriveBackup {
  DriveBackup._();
  static final DriveBackup instance = DriveBackup._();

  static const _scopes = [drive.DriveApi.driveAppdataScope];
  final GoogleSignIn _signIn = GoogleSignIn.instance;
  GoogleSignInAccount? _user;
  Future<void>? _init;

  /// google_sign_in 7 must be initialised once before anything else.
  Future<void> _ready() => _init ??= _signIn.initialize(
        serverClientId: kGoogleWebClientId.isEmpty ? null : kGoogleWebClientId,
      );

  String? get accountEmail => _user?.email;

  /// Shows Google's sign-in and asks for access to the app's hidden Drive
  /// folder. Must be called from a button tap. Returns true if connected.
  Future<bool> connect() async {
    try {
      await _ready();
      _user = await _signIn.authenticate(scopeHint: _scopes);
      await _user!.authorizationClient.authorizeScopes(_scopes);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Signs in quietly if the user did before. Never shows any UI.
  Future<GoogleSignInAccount?> _quiet() async {
    await _ready();
    _user ??= await (_signIn.attemptLightweightAuthentication() ?? Future.value(null));
    return _user;
  }

  /// The linked Google account's email, or null if none (checks quietly).
  Future<String?> linkedEmail() async {
    try {
      return (await _quiet())?.email;
    } catch (_) {
      return null;
    }
  }

  Future<void> disconnect() async {
    try {
      await _ready();
      await _signIn.disconnect();
    } catch (_) {}
    _user = null;
  }

  Future<drive.DriveApi?> _api() async {
    try {
      final account = await _quiet();
      if (account == null) return null;
      final auth = await account.authorizationClient.authorizationForScopes(_scopes);
      if (auth == null) return null; // needs the user to link again from Settings
      return drive.DriveApi(auth.authClient(scopes: _scopes));
    } catch (_) {
      return null;
    }
  }

  /// Drive file names are flat, so "media/abc.bin" becomes "media__abc.bin".
  static String remoteName(String relPath) => relPath.replaceAll('/', '__');
  static String localName(String remote) => remote.replaceAll('__', '/');

  Future<Map<String, String>> _listIds(drive.DriveApi api) async {
    final ids = <String, String>{};
    String? token;
    do {
      final page = await api.files.list(
        spaces: 'appDataFolder',
        $fields: 'nextPageToken, files(id, name)',
        pageSize: 1000,
        pageToken: token,
      );
      for (final f in page.files ?? <drive.File>[]) {
        if (f.name != null && f.id != null) ids[f.name!] = f.id!;
      }
      token = page.nextPageToken;
    } while (token != null);
    return ids;
  }

  /// Uploads files (paths relative to [root]). Returns the ones that worked.
  Future<Set<String>> upload(Directory root, Iterable<String> relPaths) async {
    final api = await _api();
    if (api == null) return {};
    final existing = await _listIds(api);
    final done = <String>{};
    for (final rel in relPaths) {
      final file = File('${root.path}/$rel');
      if (!await file.exists()) {
        done.add(rel); // nothing to upload any more
        continue;
      }
      final name = remoteName(rel);
      final media = drive.Media(file.openRead(), await file.length());
      try {
        final id = existing[name];
        if (id != null) {
          await api.files.update(drive.File(), id, uploadMedia: media);
        } else {
          await api.files.create(
            drive.File()
              ..name = name
              ..parents = ['appDataFolder'],
            uploadMedia: media,
          );
        }
        done.add(rel);
      } catch (_) {
        // stays pending, retried next time
      }
    }
    return done;
  }

  /// Uploads (or replaces) one small file from memory.
  Future<bool> uploadBytes(String name, List<int> bytes) async {
    final api = await _api();
    if (api == null) return false;
    try {
      final existing = await _listIds(api);
      final media = drive.Media(Stream.value(bytes), bytes.length);
      final id = existing[name];
      if (id != null) {
        await api.files.update(drive.File(), id, uploadMedia: media);
      } else {
        await api.files.create(
          drive.File()
            ..name = name
            ..parents = ['appDataFolder'],
          uploadMedia: media,
        );
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Downloads everything into [root]. Returns how many files came down.
  Future<int> downloadAll(Directory root) async {
    final api = await _api();
    if (api == null) throw StateError('Not signed in to Google Drive');
    final ids = await _listIds(api);
    var count = 0;
    for (final entry in ids.entries) {
      final target = File('${root.path}/${localName(entry.key)}');
      await target.parent.create(recursive: true);
      final media = await api.files.get(entry.value,
          downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;
      final sink = target.openWrite();
      await media.stream.pipe(sink);
      count++;
    }
    return count;
  }

  Future<void> deleteAll() async {
    final api = await _api();
    if (api == null) return;
    final ids = await _listIds(api);
    for (final id in ids.values) {
      try {
        await api.files.delete(id);
      } catch (_) {}
    }
  }
}
