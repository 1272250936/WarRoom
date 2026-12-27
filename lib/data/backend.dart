import 'dart:async';
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'models.dart';

/// An error with words written for people.
class Oops implements Exception {
  Oops(this.message, [this.code = 'failed']);
  final String message, code;
  @override
  String toString() => message;
}

Oops oops(Object e) {
  if (e is Oops) return e;
  if (e is AuthRetryableFetchException) return Oops('No internet. Try again when you are online', 'offline');
  final m = switch (e) { PostgrestException x => x.message, StorageException x => x.message, AuthException x => x.message, _ => '$e' };
  if (RegExp(r'SocketException|ClientException|Failed host|Connection|TimeoutException|network', caseSensitive: false).hasMatch(m)) return Oops('No internet. Try again when you are online', 'offline');
  if (RegExp(r'Invalid login credentials', caseSensitive: false).hasMatch(m)) return Oops('That username or password is not right');
  if (RegExp(r'banned', caseSensitive: false).hasMatch(m)) return Oops('This account is switched off');
  if (RegExp(r'rate limit|too many', caseSensitive: false).hasMatch(m)) return Oops('Too many tries. Wait a minute and try again');
  if (RegExp(r'row-level security|permission denied', caseSensitive: false).hasMatch(m)) return Oops('You are not allowed to do this');
  if (RegExp(r'duplicate key', caseSensitive: false).hasMatch(m)) return Oops('That is already in the list');
  if (RegExp(r'different from the old', caseSensitive: false).hasMatch(m)) return Oops('Choose a new password, not the old one');
  // Messages raised by our own database rules are already written for people.
  if (RegExp(r'^(Only the PR|The PR team|New PR work|Choose |Only the marathon|Only the person who|No contacts are left|This contact is not|That list cannot)').hasMatch(m)) return Oops(m);
  return Oops('That did not work. Try again');
}

/// Everything the app asks of the server, so tests can stand in for it.
abstract class Backend {
  String? get userId;
  bool get mustChoosePassword;
  Stream<String> get authEvents;
  Future<void> login(String username, String password);
  Future<void> logout();
  Future<void> setPassword(String password);
  Future<List<Json>> rows(String table);
  Future<List<Json>> rpc(String name);
  /// Runs a function in the database.
  Future<Object?> run(String name, Json args);
  Future<Json> insert(String table, Json row);
  Future<void> insertMany(String table, List<Json> rows);
  Future<Json> update(String table, String id, Json change);
  /// Fails when the row was not deleted.
  Future<void> delete(String table, String id);
  Future<Json> call(String function, Json body);
  Future<void> upload(String bucket, String path, Uint8List bytes, String mime);
  /// Deletes every file in a folder. An empty folder is fine.
  Future<void> deleteFolder(String bucket, String folder);
  Future<Uint8List> download(String bucket, String path);
  Future<String> signedUrl(String bucket, String path);
  Future<String?> newestFile(String bucket);
}

class SupabaseBackend implements Backend {
  SupabaseClient get _c => Supabase.instance.client;
  static const _wait = Duration(seconds: 20);
  Future<T> _try<T>(Future<T> Function() f, [Duration wait = _wait]) async {
    try {
      return await f().timeout(wait);
    } catch (e) {
      throw oops(e);
    }
  }

  @override
  String? get userId => _c.auth.currentUser?.id;
  @override
  bool get mustChoosePassword => _c.auth.currentUser?.userMetadata?['choose_password'] == true;
  @override
  Stream<String> get authEvents => _c.auth.onAuthStateChange.map((e) => e.event.name);
  /// Supabase needs an address. This one is never shown and can never receive mail.
  @override
  Future<void> login(String username, String password) => _try(() => _c.auth.signInWithPassword(email: '$username@warroom.invalid', password: password));
  @override
  Future<void> logout() async {
    try {
      await _c.auth.signOut(scope: SignOutScope.local).timeout(const Duration(seconds: 5));
    } catch (_) {/* the phone forgets the login even with no internet */}
  }

  @override
  Future<void> setPassword(String password) => _try(() => _c.auth.updateUser(UserAttributes(password: password, data: {'choose_password': false})));

  /// Reads every row, a page at a time, because the server returns at most 1,000 at once.
  @override
  Future<List<Json>> rows(String table) => _try(() async {
    final all = <Json>[];
    while (true) {
      final page = await _c.from(table).select().order('id').range(all.length, all.length + 999);
      all.addAll(page);
      if (page.length < 1000) return all;
    }
  }, const Duration(seconds: 45));
  @override
  Future<List<Json>> rpc(String name) => _try(() async => List<Json>.from(await _c.rpc(name) as List));
  @override
  Future<Object?> run(String name, Json args) => _try(() async => await _c.rpc(name, params: args), const Duration(seconds: 40));
  @override
  Future<Json> insert(String table, Json row) => _try(() async => await _c.from(table).insert(row).select().single());
  @override
  Future<void> insertMany(String table, List<Json> rows) => _try(() async => await _c.from(table).insert(rows));
  @override
  Future<Json> update(String table, String id, Json change) => _try(() async => await _c.from(table).update(change).eq('id', id).select().single());
  @override
  Future<void> delete(String table, String id) => _try(() async => await _c.from(table).delete().eq('id', id).select('id').single());
  @override
  Future<Json> call(String function, Json body) => _try(() async {
    try {
      return Json.from((await _c.functions.invoke(function, body: body)).data as Map);
    } on FunctionException catch (e) {
      final d = e.details;
      if (d is Map && d['error'] is String) throw Oops(d['error'], d['code'] ?? 'failed');
      throw Oops('That did not work. Try again');
    }
  }, const Duration(seconds: 40));
  @override
  Future<void> upload(String bucket, String path, Uint8List bytes, String mime) =>
      _try(() async => await _c.storage.from(bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime)), const Duration(seconds: 90));
  @override
  Future<void> deleteFolder(String bucket, String folder) => _try(() async {
    final b = _c.storage.from(bucket);
    Future<List<String>> left() async => [for (final f in await b.list(path: folder)) '$folder/${f.name}'];
    final files = await left();
    if (files.isEmpty) return;
    await b.remove(files);
    // The server says nothing when it was not allowed to delete.
    if ((await left()).isNotEmpty) throw Oops('The file could not be deleted. Try again');
  });
  @override
  Future<Uint8List> download(String bucket, String path) => _try(() => _c.storage.from(bucket).download(path), const Duration(seconds: 60));
  /// Links stop working after 10 minutes.
  @override
  Future<String> signedUrl(String bucket, String path) => _try(() => _c.storage.from(bucket).createSignedUrl(path, 600));
  @override
  Future<String?> newestFile(String bucket) => _try(() async {
    final l = await _c.storage.from(bucket).list(searchOptions: const SearchOptions(limit: 1, sortBy: SortBy(column: 'name', order: 'desc')));
    return l.isEmpty ? null : l.first.name;
  });
}
