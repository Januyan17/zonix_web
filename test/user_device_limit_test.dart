import 'package:flutter_test/flutter_test.dart';
import 'package:zonixweb/features/shops/models/shop_user.dart';
import 'package:zonixweb/features/shops/models/user_device_limit.dart';

ShopUser _user(String id, {int? limit, String role = 'staff'}) => ShopUser(
  id: id,
  username: id,
  displayName: id,
  email: '$id@shop.zonix.local',
  role: role,
  isEnabled: true,
  createdAt: '',
  updatedAt: '',
  isDeleted: false,
  maxActiveDevices: limit,
);

void main() {
  test('a staff member without their own limit gets one device', () {
    expect(UserDeviceLimit.limitOf(_user('a')), 1);
  });

  test('a staff member keeps the limit the admin gave them', () {
    expect(UserDeviceLimit.limitOf(_user('a', limit: 3)), 3);
  });

  test('a stored limit below one counts as one', () {
    expect(UserDeviceLimit.limitOf(_user('a', limit: 0)), 1);
  });

  test('any limit of one or more is accepted', () {
    expect(UserDeviceLimit.limitError('1'), isNull);
    expect(UserDeviceLimit.limitError('10'), isNull);
  });

  test('empty, zero or text shows an error', () {
    expect(UserDeviceLimit.limitError(''), isNotNull);
    expect(UserDeviceLimit.limitError('0'), isNotNull);
    expect(UserDeviceLimit.limitError('abc'), isNotNull);
  });

  test('an owner without their own limit keeps the shop owner value', () {
    expect(
      UserDeviceLimit.limitOf(_user('o', role: 'owner'), ownerDefault: 3),
      3,
    );
  });

  test('an owner keeps the limit the admin gave them', () {
    expect(
      UserDeviceLimit.limitOf(
        _user('o', role: 'owner', limit: 2),
        ownerDefault: 3,
      ),
      2,
    );
  });
}
