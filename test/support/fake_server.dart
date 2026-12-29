import 'dart:convert';
import 'dart:io';

/// Máy chủ giả trong bộ nhớ, mô phỏng ngữ nghĩa REST của backend thật
/// (upsert theo người dùng + id) để kiểm thử client mà không cần mạng/DB.
class FakeServer {
  FakeServer._(this._http);

  final HttpServer _http;
  final Map<String, FakeAccount> accounts = {};

  /// Ép một đường dẫn trả về mã lỗi, ví dụ {'/sync/download': 500}.
  final Map<String, int> failures = {};

  /// Can thiệp tuỳ ý: trả về mã trạng thái để từ chối, null để xử lý bình thường.
  int? Function(String method, String path)? intercept;
  final List<String> requests = [];

  String get url => 'http://127.0.0.1:${_http.port}';

  static Future<FakeServer> start() async {
    final server =
        FakeServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    server._http.listen(server._handle);
    return server;
  }

  Future<void> stop() => _http.close(force: true);

  FakeAccount addAccount(String username, String password) => accounts[username] =
      FakeAccount('id-$username', username, password);

  static const _tables = {
    'wallets': 'wallets',
    'groups': 'groups',
    'transactions': 'transactions',
    'budgets': 'budgets',
    'loans': 'loans',
    'reminders': 'reminders',
  };

  Future<void> _handle(HttpRequest req) async {
    final raw = await utf8.decoder.bind(req).join();
    final path = req.uri.path;
    requests.add('${req.method} $path');
    final body = raw.isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    final forced = failures[path] ?? intercept?.call(req.method, path);
    if (forced != null) return _reply(req, forced, {'error': 'giả lập lỗi'});
    if (path == '/health') return _reply(req, 200, {'status': 'OK'});

    if (path == '/auth/login') {
      final account = accounts[body['username']];
      if (account == null || account.password != body['password']) {
        return _reply(req, 401, {'error': 'Sai tên đăng nhập hoặc mật khẩu'});
      }
      if (account.locked) {
        return _reply(req, 403, {'error': 'Tài khoản đã bị khóa.'});
      }
      return _reply(req, 200, account.session());
    }
    if (path == '/auth/register') {
      final name = body['username'].toString();
      if (accounts.containsKey(name)) {
        return _reply(req, 409, {'error': 'Tên đăng nhập đã tồn tại'});
      }
      final account = addAccount(name, body['password'].toString());
      return _reply(req, 201, account.session());
    }

    final token =
        req.headers.value('authorization')?.replaceFirst('Bearer ', '');
    final account = accounts.values
        .where((a) => 'token-${a.username}' == token)
        .firstOrNull;
    if (account == null) return _reply(req, 401, {'error': 'token'});

    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    if (path == '/sync/download') {
      final since = int.tryParse(req.uri.queryParameters['since'] ?? '');
      return _reply(req, 200, {
        for (final t in FakeAccount.tables)
          t: [
            for (final e in account.data[t]!.entries)
              if (since == null
                  ? e.value['isDeleted'] != true && e.value['isDeleted'] != 1
                  : (account.versions['$t/${e.key}'] ?? 0) > since)
                e.value
          ],
        'syncedAt': '${account.version}',
      });
    }
    if (path == '/sync/data' && req.method == 'DELETE') {
      if (body['password'] != account.password) {
        return _reply(req, 403, {'error': 'Mật khẩu không đúng'});
      }
      for (final t in FakeAccount.tables) {
        for (final id in account.data[t]!.keys) {
          account.put(t, {'id': id, 'isDeleted': true});
        }
      }
      return _reply(req, 200, {'message': 'ok'});
    }
    if (path == '/sync/upload') {
      for (final t in FakeAccount.tables) {
        for (final row in (body[t] as List? ?? const [])) {
          account.put(t, Map<String, dynamic>.from(row as Map));
        }
      }
      return _reply(req, 200, {'message': 'ok'});
    }
    final table = path.startsWith('/loans/payments')
        ? 'loanPayments'
        : _tables[parts.first];
    if (table != null && req.method == 'POST' && parts.last != 'init') {
      account.put(table, body);
      return _reply(req, 201, {'id': body['id']});
    }
    if (table != null && req.method == 'PUT') {
      final row = account.data[table]![parts.last];
      if (row == null) return _reply(req, 404, {'error': 'không có'});
      final base = body.remove('balanceBase') as num?;
      if (base != null) {
        body['balance'] =
            (row['balance'] as num) + (body['balance'] as num) - base;
      }
      account.put(table, {...body, 'id': row['id']});
      return _reply(req, 200, {'message': 'ok'});
    }
    return _reply(req, 200, {'message': 'ok'});
  }

  Future<void> _reply(HttpRequest req, int status, Object body) async {
    req.response.statusCode = status;
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(body));
    await req.response.close();
  }
}

class FakeAccount {
  FakeAccount(this.id, this.username, this.password);

  static const tables = [
    'wallets',
    'groups',
    'transactions',
    'budgets',
    'loans',
    'loanPayments',
    'reminders',
  ];

  final String id;
  final String username;
  final String password;
  bool locked = false;

  /// Số thứ tự thay đổi, đóng vai trò "updatedAt" của máy chủ thật.
  int version = 0;
  final Map<String, int> versions = {};
  final Map<String, Map<String, Map<String, dynamic>>> data = {
    for (final t in tables) t: {},
  };

  void put(String table, Map<String, dynamic> row) {
    final id = row['id'].toString();
    (data[table]![id] ??= {})
      ..addAll(row)
      ..remove('requestId')
      ..remove('editAgeMs');
    versions['$table/$id'] = ++version;
  }

  Map<String, dynamic>? row(String table, Object id) => data[table]!['$id'];

  Map<String, dynamic> session() => {
        'token': 'token-$username',
        'refreshToken': 'refresh-$username',
        'user': {
          'id': id,
          'username': username,
          'email': '$username@test.local',
          'displayName': username,
        },
      };
}
