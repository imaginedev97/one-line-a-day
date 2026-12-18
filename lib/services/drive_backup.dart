import 'dart:io';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;

/// Backs up the already-encrypted vault files to the user's own Google Drive.
///
/// Uses Drive's hidden "app data" folder: the files don't clutter the user's
/// Drive, only this app can see them, and they still count against the user's
/// own storage (so it costs you nothing to run).
class DriveBackup {
  DriveBackup._();
  static final DriveBackup instance = DriveBackup._();

  final GoogleSignIn _signIn = GoogleSignIn(scopes: [drive.DriveApi.driveAppdataScope]);

  String? get accountEmail => _signIn.currentUser?.email;

  /// Shows Google's sign-in. Returns true if the user connected.
  Future<bool> connect() async {
    try {
      final account = await _signIn.signIn();
      return account != null;
    } catch (_) {
      return false;
    }
  }

  /// The linked Google account's email, or null if none (checks quietly).
  Future<String?> linkedEmail() async {
    try {
      final a = _signIn.currentUser ?? await _signIn.signInSilently();
      return a?.email;
    } catch (_) {
      return null;
    }
  }

  Future<void> disconnect() async {
    try {
      await _signIn.disconnect();
    } catch (_) {}
  }

  Future<drive.DriveApi?> _api() async {
    final account = _signIn.currentUser ?? await _signIn.signInSilently();
    if (account == null) return null;
    final client = await _signIn.authenticatedClient();
    if (client == null) return null;
    return drive.DriveApi(client);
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
