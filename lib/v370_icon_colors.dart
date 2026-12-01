import 'package:flutter/material.dart';

final Map<IconData, Color> v370IconColors = {
  Icons.search: Color(0xFF83D8CE),
  Icons.notifications_none: Color(0xFFF8C568),
  Icons.more_vert: Color(0xFFD4DCE8),
  Icons.arrow_back: Color(0xFFC2C7D1),
  Icons.home_outlined: Color(0xFFA5D6A7),
  Icons.assignment_outlined: Color(0xFF92A9FF),
  Icons.people_outline: Color(0xFFC69AFF),
  Icons.people_outline_rounded: Color(0xFFC69AFF),
  Icons.grid_view_outlined: Color(0xFFE3BA91),
  Icons.chevron_left: Color(0xFF8799AD),
  Icons.chevron_right: Color(0xFF8799AD),
  Icons.expand_more: Color(0xFF8799AD),
  Icons.keyboard_arrow_down: Color(0xFF8799AD),
  Icons.filter_list: Color(0xFFB9CE79),
  Icons.person_outline: Color(0xFFD5B3FF),
  Icons.call_outlined: Color(0xFF57D7F5),
  Icons.email_outlined: Color(0xFFFFD166),
  Icons.mail_outline: Color(0xFFFFD166),
  Icons.location_on_outlined: Color(0xFFFF9F80),
  Icons.person_add_outlined: Color(0xFF8CD9AD),
  Icons.numbers: Color(0xFFB4BCE6),
  Icons.phone_android: Color(0xFF76B9FF),
  Icons.phone_android_outlined: Color(0xFF76B9FF),
  Icons.smartphone: Color(0xFF76B9FF),
  Icons.smartphone_outlined: Color(0xFF76B9FF),
  Icons.build_outlined: Color(0xFFB09AF5),
  Icons.account_balance_wallet_outlined: Color(0xFF80D5B5),
  Icons.local_shipping_outlined: Color(0xFFF3B88C),
  Icons.task_alt_rounded: Color(0xFFC7D99A),
  Icons.photo_library_outlined: Color(0xFFE5A0C9),
  Icons.photo_camera_outlined: Color(0xFFD3A6F1),
  Icons.assignment_return_outlined: Color(0xFFE7C6A5),
  Icons.history: Color(0xFFA2B6D9),
  Icons.schedule: Color(0xFFB9A4E0),
  Icons.schedule_outlined: Color(0xFFB9A4E0),
  Icons.event_outlined: Color(0xFF90C9E9),
  Icons.inventory_2_outlined: Color(0xFFD9B36C),
  Icons.calendar_month_outlined: Color(0xFFE8DFCD),
  Icons.calendar_today: Color(0xFFE8DFCD),
  Icons.calendar_today_outlined: Color(0xFFE8DFCD),
  Icons.event_available_outlined: Color(0xFF8CB5E8),
  Icons.event_busy_outlined: Color(0xFFE9958D),
  Icons.hourglass_top: Color(0xFFEBC56F),
  Icons.edit_calendar: Color(0xFFA8A1F2),
  Icons.check_circle_outline: Color(0xFF6BE6A0),
  Icons.notification_important_outlined: Color(0xFFFFAD62),
  Icons.priority_high: Color(0xFFFFAD62),
  Icons.dashboard_outlined: Color(0xFF9AC4FF),
  Icons.handyman_outlined: Color(0xFFD4A3E7),
  Icons.payments_outlined: Color(0xFF9DDF88),
  Icons.layers_outlined: Color(0xFFE6D08A),
  Icons.insights_outlined: Color(0xFF73C8BA),
  Icons.bar_chart: Color(0xFFA8A0D4),
  Icons.bar_chart_outlined: Color(0xFFA8A0D4),
  Icons.swap_horiz: Color(0xFFD5C69B),
  Icons.swap_horiz_rounded: Color(0xFFD5C69B),
  Icons.sync_alt_rounded: Color(0xFFD5C69B),
  Icons.arrow_upward_rounded: Color(0xFF52CF91),
  Icons.arrow_downward_rounded: Color(0xFFF28B9E),
  Icons.remove_rounded: Color(0xFFA0A7B4),
  Icons.storefront_outlined: Color(0xFFC8A68D),
  Icons.receipt_long_outlined: Color(0xFFB1CFE8),
  Icons.sell_outlined: Color(0xFFE6AF79),
  Icons.tag: Color(0xFFE6AF79),
  Icons.add: Color(0xFFF2E5B5),
  Icons.add_circle_outline: Color(0xFFF2E5B5),
  Icons.edit_outlined: Color(0xFFAF83F2),
  Icons.delete_outline: Color(0xFFFF6675),
  Icons.close: Color(0xFFADB3C0),
  Icons.undo: Color(0xFF92C6B0),
  Icons.refresh: Color(0xFF69BDE0),
  Icons.sync: Color(0xFF69BDE0),
  Icons.copy_outlined: Color(0xFFC9B5D9),
  Icons.open_in_new: Color(0xFF83A4EB),
  Icons.picture_as_pdf_outlined: Color(0xFFF0A6A6),
  Icons.info_outline: Color(0xFF9EB9F5),
  Icons.search_off: Color(0xFFB4A9A0),
  Icons.cancel_outlined: Color(0xFFDA9B83),
  Icons.phonelink_lock_outlined: Color(0xFFD0B478),
  Icons.memory: Color(0xFF9BCBCB),
  Icons.link: Color(0xFFB5C8F2),
  Icons.settings_outlined: Color(0xFFBAC6B8),
  Icons.palette_outlined: Color(0xFFE9B5E9),
  Icons.animation_outlined: Color(0xFFDCD1F8),
  Icons.cloud_upload_outlined: Color(0xFF8CB7CC),
  Icons.restore: Color(0xFFA9CF9E),
  Icons.folder_open: Color(0xFFE1BE80),
  Icons.table_chart_outlined: Color(0xFF83C6A1),
  Icons.verified_user_outlined: Color(0xFFB8D9BD),
  Icons.language: Color(0xFF7D9FE1),
  Icons.note_add_outlined: Color(0xFFD7CEBC),
  Icons.description_outlined: Color(0xFFBFC9E1),
  Icons.swap_vert: Color(0xFF9FAEBB),
  Icons.radio_button_checked: Color(0xFFD7A9B8),
  Icons.radio_button_unchecked: Color(0xFFD7A9B8),
 };

class V370Icon extends StatelessWidget {
  const V370Icon(this.icon, {super.key, this.size, this.color, this.semanticLabel, this.textDirection});
  final IconData? icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;
  final TextDirection? textDirection;
  @override
  Widget build(BuildContext context) {
    final original = v370IconColors[icon] ?? color;
    final light = Theme.of(context).brightness == Brightness.light;
    final adapted = original == null || !light ? original : _lightIcon(original);
    return Icon(icon, size: size, color: adapted, semanticLabel: semanticLabel,
      textDirection: textDirection);
  }

  static Color _lightIcon(Color original) {
    // Keep the original hue while ensuring a readable icon on light cards.
    var hsl = HSLColor.fromColor(original);
    if (hsl.lightness > .37) hsl = hsl.withLightness(.37);
    if (hsl.saturation > .78) hsl = hsl.withSaturation(.78);
    var result = hsl.toColor();
    while (result.computeLuminance() > .18 && hsl.lightness > .05) {
      hsl = hsl.withLightness((hsl.lightness - .025).clamp(0.0, 1.0).toDouble());
      result = hsl.toColor();
    }
    return result;
  }
}
