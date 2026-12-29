int _lastId = 0;

/// Sinh id số cho ví / nhóm / ngân sách.
///
/// Không dùng "lớn nhất + 1": id của bản ghi đã xoá mềm sẽ bị cấp lại, và hai
/// thiết bị cùng tài khoản sẽ cấp trùng id rồi ghi đè nhau trên máy chủ.
/// Dựa trên số giây kể từ 2025 nên luôn tăng (giữ thứ tự tạo) và nằm trong
/// INT 32-bit của PostgreSQL đến khoảng năm 2093.
int newClientId([Iterable<int> taken = const []]) {
  final used = taken.toSet();
  final seconds =
      DateTime.now().difference(DateTime.utc(2025)).inSeconds.clamp(0, 1 << 31);
  var id = 1000000 + seconds;
  if (id <= _lastId) id = _lastId + 1;
  while (used.contains(id)) {
    id++;
  }
  return _lastId = id;
}
