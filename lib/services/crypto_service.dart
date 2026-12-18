import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Owns the vault's master key.
///
/// * A random 256-bit master key encrypts everything (AES-256-GCM).
/// * The key lives in the phone's secure storage (Android Keystore /
///   iOS Keychain) and is only loaded into memory after a fingerprint check.
/// * With Google Drive backup on, a copy of the key is kept in the Drive's
///   hidden app folder, next to the encrypted backup. That is what lets a
///   new phone get everything back just by signing in to the same Google
///   account. Nobody else can read the memories; someone with full access
///   to the Google account could, which is the usual trade-off for
///   "sign in to restore".
/// * With "this phone only", the key never leaves the phone.
class CryptoService {
  CryptoService._();
  static final CryptoService instance = CryptoService._();

  static const _keyName = 'vault_master_key_v1';

  final _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );
  final _aes = AesGcm.with256bits();

  SecretKey? _key; // in memory only while the app is unlocked
  Uint8List? _keyBytes;

  bool get isUnlocked => _key != null;

  Future<bool> hasStoredKey() async => (await _storage.read(key: _keyName)) != null;

  /// Makes a new master key and stores it on this phone.
  Future<void> createVault() async {
    final rnd = Random.secure();
    await _use(Uint8List.fromList(List<int>.generate(32, (_) => rnd.nextInt(256))));
  }

  /// Call only after a successful fingerprint (or PIN) check.
  Future<void> loadKeyFromDevice() async {
    final b64 = await _storage.read(key: _keyName);
    if (b64 == null) throw StateError('No key on this phone');
    _keyBytes = base64Decode(b64);
    _key = SecretKey(_keyBytes!);
  }

  /// The key's bytes, for the Google Drive copy. Only while unlocked.
  Uint8List get keyBytesForBackup {
    final k = _keyBytes;
    if (k == null) throw StateError('Vault is locked');
    return k;
  }

  /// Restoring on a new phone: takes the key downloaded from Google Drive.
  Future<void> importKey(List<int> bytes) async {
    if (bytes.length != 32) throw const FormatException('Not a vault key');
    await _use(Uint8List.fromList(bytes));
  }

  Future<void> _use(Uint8List bytes) async {
    await _storage.write(key: _keyName, value: base64Encode(bytes));
    _keyBytes = bytes;
    _key = SecretKey(bytes);
  }

  void lock() {
    _key = null;
    _keyBytes = null;
  }

  Future<void> forgetDeviceKey() async {
    lock();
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
}
