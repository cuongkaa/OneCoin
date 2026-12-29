import 'dart:math';

final Random _random = Random.secure();

/// Sinh id số cho ví / nhóm / ngân sách.
///
/// Không dùng "lớn nhất + 1": id của bản ghi đã xoá mềm sẽ bị cấp lại, và hai
/// thiết bị cùng tài khoản sẽ cấp trùng id rồi ghi đè nhau trên máy chủ.
/// Giới hạn trong INT 32-bit của PostgreSQL, bắt đầu cao hơn vùng id mặc định.
int newClientId([Iterable<int> taken = const []]) {
  final used = taken.toSet();
  while (true) {
    final id = 1000000 + _random.nextInt(0x7FFFFFFF - 1000000);
    if (!used.contains(id)) return id;
  }
}
