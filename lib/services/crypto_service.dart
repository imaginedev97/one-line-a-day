import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'wordlist.dart';

/// Result of creating a brand-new vault.
class NewVault {
  final List<String> words;
  final Uint8List wrappedKey;
  NewVault(this.words, this.wrappedKey);
}

/// Owns the vault's master key.
///
/// * A random 256-bit master key encrypts everything (AES-256-GCM).
/// * The master key lives in the phone's secure keystore (Android Keystore /
///   iOS Keychain) and is only loaded into memory after a fingerprint check.
/// * A copy of the master key is "wrapped" (encrypted) with a key derived from
///   the 12-word recovery phrase. That wrapped copy is safe to back up: without
///   the phrase it is useless. It is how a new phone gets the vault back.
class CryptoService {
  CryptoService._();
  static final CryptoService instance = CryptoService._();

  static const _keyName = 'vault_master_key_v1';
  static const _kdfIterations = 120000;
  static const _wrapVersion = 1;

  final _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );
  final _aes = AesGcm.with256bits();

  SecretKey? _key; // in memory only while the app is unlocked

  bool get isUnlocked => _key != null;

  Future<bool> hasStoredKey() async => (await _storage.read(key: _keyName)) != null;

  /// Makes a new master key and recovery phrase, stores the key on this phone,
  /// and returns the phrase plus the wrapped copy for backup.
  Future<NewVault> createVault() async {
    final rnd = Random.secure();
    final master = List<int>.generate(32, (_) => rnd.nextInt(256));
    final words = List<String>.generate(12, (_) => kWords[rnd.nextInt(kWords.length)]);
    final wrapped = await _wrap(master, words);
    await _storage.write(key: _keyName, value: base64Encode(master));
    _key = SecretKey(master);
    return NewVault(words, wrapped);
  }

  /// Call only after a successful fingerprint check.
  Future<void> loadKeyFromDevice() async {
    final b64 = await _storage.read(key: _keyName);
    if (b64 == null) throw StateError('No key on this phone');
    _key = SecretKey(base64Decode(b64));
  }

  /// Unlocks with the recovery phrase (new phone, or a fingerprint problem).
  /// Returns false if the phrase is wrong.
  Future<bool> unlockWithPhrase(List<String> words, Uint8List wrappedKey) async {
    try {
      final master = await _unwrap(wrappedKey, words);
      await _storage.write(key: _keyName, value: base64Encode(master));
      _key = SecretKey(master);
      return true;
    } catch (_) {
      return false;
    }
  }

  void lock() => _key = null;

  Future<void> forgetDeviceKey() async {
    _key = null;
    await _storage.delete(key: _keyName);
  }

  /// nonce (12) + ciphertext + MAC (16)
  Future<Uint8List> encrypt(List<int> plain) async {
    final box = await _aes.encrypt(plain, secretKey: _requireKey());
    return box.concatenation();
  }

  Future<Uint8List> decrypt(List<int> data) async {
    final box = SecretBox.fromConcatenation(data, nonceLength: 12, macLength: 16);
    final plain = await _aes.decrypt(box, secretKey: _requireKey());
    return Uint8List.fromList(plain);
  }

  SecretKey _requireKey() {
    final k = _key;
    if (k == null) throw StateError('Vault is locked');
    return k;
  }

  static List<String> normalise(List<String> words) =>
      words.map((w) => w.trim().toLowerCase()).where((w) => w.isNotEmpty).toList();

  Future<SecretKey> _kek(List<String> words, List<int> salt) {
    final pbkdf2 = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: _kdfIterations, bits: 256);
    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(normalise(words).join(' '))),
      nonce: salt,
    );
  }

  // Layout: [version(1)] [salt(16)] [nonce + ciphertext + mac]
  Future<Uint8List> _wrap(List<int> master, List<String> words) async {
    final rnd = Random.secure();
    final salt = List<int>.generate(16, (_) => rnd.nextInt(256));
    final box = await _aes.encrypt(master, secretKey: await _kek(words, salt));
    return Uint8List.fromList([_wrapVersion, ...salt, ...box.concatenation()]);
  }

  Future<List<int>> _unwrap(Uint8List blob, List<String> words) async {
    if (blob.isEmpty || blob[0] != _wrapVersion) throw const FormatException('Unknown key format');
    final salt = blob.sublist(1, 17);
    final box = SecretBox.fromConcatenation(blob.sublist(17), nonceLength: 12, macLength: 16);
    return _aes.decrypt(box, secretKey: await _kek(words, salt));
  }
}
