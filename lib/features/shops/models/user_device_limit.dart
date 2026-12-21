import 'package:zonixweb/features/shops/models/shop_user.dart';

class UserDeviceLimit {
  UserDeviceLimit._();

  static int limitOf(ShopUser user, {int ownerDefault = 1}) {
    final own = user.maxActiveDevices;
    if (own != null && own >= 1) return own;
    return user.role == 'owner' ? ownerDefault : 1;
  }

  static String? limitError(String input) {
    final value = int.tryParse(input.trim());
    if (value == null || value < 1) return 'Enter 1 or more devices';
    return null;
  }
}
