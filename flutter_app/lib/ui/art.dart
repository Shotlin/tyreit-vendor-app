import 'package:flutter/material.dart';

/// The app's own icons (design/icons-sheet.png). Any other icon is Material's.
final Map<IconData, String> _drawn = {
  Icons.home: 'shop',
  Icons.home_outlined: 'shop',
  Icons.storefront: 'shop',
  Icons.assignment: 'orders',
  Icons.assignment_outlined: 'orders',
  Icons.inventory_2: 'stock',
  Icons.inventory_2_outlined: 'stock',
  Icons.account_balance_wallet: 'money',
  Icons.account_balance_wallet_outlined: 'money',
  Icons.point_of_sale: 'counter',
  Icons.insights: 'numbers',
  Icons.verified_user: 'warranty',
  Icons.chat: 'alerts',
  Icons.group: 'helpers',
  Icons.help: 'help',
  Icons.help_outline: 'help',
  Icons.photo_camera: 'camera',
  Icons.add_a_photo: 'camera',
  Icons.qr_code_scanner: 'barcode',
  Icons.receipt_long: 'bill',
  Icons.schedule: 'clock',
  Icons.delivery_dining: 'truck',
  Icons.add_circle_outline: 'addtyre',
};

class AppIcon extends StatelessWidget {
  final IconData icon;
  final double? size;
  final Color? color;
  const AppIcon(this.icon, {super.key, this.size, this.color});
  @override
  Widget build(BuildContext context) {
    final name = _drawn[icon];
    return name == null ? Icon(icon, size: size, color: color) : ImageIcon(AssetImage('assets/icons/$name.png'), size: size, color: color);
  }
}

/// The picture for an empty, finished or broken page (design/states-sheet.png).
class Picture extends StatelessWidget {
  final String name;
  final double height;
  const Picture(this.name, {super.key, this.height = 150});
  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: Image.asset('assets/img/s-$name.webp', height: height, errorBuilder: (_, _, _) => const SizedBox.shrink()));
}
