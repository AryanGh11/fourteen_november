part of '../habits_screen.dart';

const _purple = Color(0xFF21162F);
const _swatches = [
  AppColors.primary,
  AppColors.accent,
  Color(0xFFFFC189),
  Color(0xFFFFE29F),
  Color(0xFFA9D89C),
  AppColors.secondary,
  Color(0xFF91CEFF),
  Color(0xFFB2B7E9),
];
const _icons = [
  LucideIcons.droplet,
  LucideIcons.phone,
  LucideIcons.book,
  LucideIcons.footprints,
  LucideIcons.smilePlus,
  LucideIcons.heart,
  LucideIcons.dumbbell,
  LucideIcons.moon,
  LucideIcons.coffee,
  LucideIcons.music,
  LucideIcons.sun,
  LucideIcons.flower2,
];
const _art = ['water', 'phone', 'book', 'walk'];
const _gap = SizedBox(height: 14);
const _space = SizedBox(width: 12);
const _days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const _bold = FontWeight.w600;
const _medium = FontWeight.w500;

extension _Palette on BuildContext {
  bool get dark => Theme.of(this).brightness == Brightness.dark;
  Color get ink =>
      dark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
  Color get muted =>
      dark ? AppColors.darkTextSecondary : const Color(0xFF686373);
  Color get accent => dark ? AppColors.primary : const Color(0xFF6951A5);
  Color get card => Theme.of(this).cardColor;
  Color get line => dark ? const Color(0xFF39373E) : const Color(0xFFE3DFE8);
  Color tone(Habit h) => dark
      ? _swatches[h.color]
      : Color.alphaBlend(
          Colors.black.withValues(alpha: .53),
          _swatches[h.color],
        );
}

TextStyle _style(
  double size, [
  FontWeight weight = FontWeight.w400,
  Color? color,
]) => TextStyle(
  fontFamily: 'Outfit',
  fontFamilyFallback: const ['Vazirmatn'],
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: 1.35,
);

Widget _text(
  String text,
  double size, {
  FontWeight weight = FontWeight.w400,
  Color? color,
  bool center = false,
  int? lines,
}) {
  final rtl = Bidi.detectRtlDirectionality(text);
  return Text(
    text,
    textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
    textAlign: center ? TextAlign.center : TextAlign.start,
    maxLines: lines,
    overflow: lines == null ? null : TextOverflow.ellipsis,
    style: _style(size, weight, color),
  );
}

Future<T?> _open<T>(BuildContext context, Widget screen) =>
    Navigator.push<T>(context, MaterialPageRoute(builder: (_) => screen));

DefaultAppBar _bar(
  BuildContext c,
  String title, {
  Widget? action,
  bool close = false,
}) => DefaultAppBar(
  leadingWidth: 64,
  leading: IconButton(
    onPressed: () => Navigator.maybePop(c),
    icon: Icon(close ? LucideIcons.x : LucideIcons.arrowLeft, size: 24),
  ),
  title: _text(title, 22, weight: _bold),
  actions: action == null ? null : [action, const SizedBox(width: 8)],
);

Widget _page(List<Widget> children, {double bottom = 18}) => SafeArea(
  top: false,
  bottom: false,
  child: Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 580),
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, 6, 20, bottom),
        children: children,
      ),
    ),
  ),
);

Widget _footer(Widget child) => SafeArea(
  top: false,
  minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
  child: Align(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 540),
      child: SizedBox(width: double.infinity, child: child),
    ),
  ),
);

Widget _button(
  String title,
  VoidCallback? tap, {
  bool secondary = false,
  IconData? icon,
}) => Builder(
  builder: (c) => FilledButton(
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 54),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      backgroundColor: secondary ? c.card : AppColors.primary,
      foregroundColor: secondary ? c.ink : _purple,
      disabledBackgroundColor: c.dark ? const Color(0xFF352F41) : null,
      disabledForegroundColor: c.dark ? const Color(0xFFA499BC) : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    onPressed: tap,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: 21), const SizedBox(width: 8)],
        Flexible(
          child: _text(
            title,
            secondary ? 16 : 17,
            weight: secondary ? _medium : _bold,
            center: true,
          ),
        ),
      ],
    ),
  ),
);

Widget _panel(
  Widget child, {
  Color? color,
  double padding = 0,
  VoidCallback? tap,
  BorderSide? border,
}) => Builder(
  builder: (c) => Material(
    color: color ?? c.card,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
      side: border ?? BorderSide.none,
    ),
    child: InkWell(
      onTap: tap,
      child: Padding(padding: EdgeInsets.all(padding), child: child),
    ),
  ),
);

Widget _badge(BuildContext c, Habit h, {double size = 48}) => Container(
  height: size,
  width: size,
  decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(size * .34),
    color: Color.alphaBlend(
      _swatches[h.color].withValues(alpha: c.dark ? .21 : .35),
      c.dark ? AppColors.darkSurface : Colors.white,
    ),
  ),
  child: h.icon < _art.length
      ? SvgPicture.asset('assets/habits/${_art[h.icon]}.svg')
      : Icon(_icons[h.icon], color: c.tone(h), size: size * .54),
);

Widget _heading(String name, {double top = 22}) => Padding(
  padding: EdgeInsets.fromLTRB(3, top, 0, 9),
  child: _text(name, 18, weight: _bold),
);

Widget _separator(BuildContext c, [double left = 48]) =>
    Divider(height: 1, color: c.line, indent: left, endIndent: 16);

Widget _row(
  BuildContext c,
  IconData icon,
  String name, {
  String? value,
  Widget? control,
  VoidCallback? tap,
  double height = 52,
}) => InkWell(
  onTap: tap,
  child: Container(
    constraints: BoxConstraints(minHeight: height),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        Icon(icon, color: c.muted, size: 20),
        _space,
        Expanded(child: _text(name, 16, weight: _medium)),
        if (control != null) control,
        if (value != null)
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: _text(
                value,
                15,
                weight: _medium,
                color: c.accent,
                lines: 2,
              ),
            ),
          ),
        if (tap != null) ...[
          const SizedBox(width: 8),
          Icon(LucideIcons.chevronRight, size: 17, color: c.muted),
        ],
      ],
    ),
  ),
);

Widget _segments(
  BuildContext c,
  List<String> options,
  int selected,
  ValueChanged<int>? change, {
  List<IconData>? icons,
  bool small = false,
}) => Container(
  padding: EdgeInsets.all(small ? 3 : 4),
  decoration: BoxDecoration(
    color: c.card,
    borderRadius: BorderRadius.circular(18),
  ),
  child: Row(
    children: [
      for (var i = 0; i < options.length; i++)
        Expanded(
          child: Semantics(
            selected: selected == i,
            button: true,
            child: Material(
              color: i == selected
                  ? (c.dark ? const Color(0xFF44395B) : const Color(0xFFE5DBFC))
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: change == null ? null : () => change(i),
                child: Container(
                  constraints: BoxConstraints(minHeight: small ? 30 : 40),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icons != null) ...[
                        Icon(
                          icons[i],
                          size: 18,
                          color: i == selected ? c.ink : c.muted,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: _text(
                          options[i],
                          small ? 14 : 15,
                          weight: i == selected ? _bold : _medium,
                          color: i == selected
                              ? (c.dark ? const Color(0xFFDACBFF) : c.accent)
                              : c.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  ),
);

Widget _step(
  BuildContext c,
  int value,
  ValueChanged<int> change, {
  int min = 1,
  int max = 999,
}) => Container(
  decoration: BoxDecoration(
    color: c.dark ? const Color(0xFF343238) : const Color(0xFFECE9F1),
    borderRadius: BorderRadius.circular(13),
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: 'Decrease',
        onPressed: value <= min ? null : () => change(value - 1),
        icon: const Icon(LucideIcons.minus),
        color: c.accent,
        iconSize: 18,
        visualDensity: VisualDensity.compact,
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 32),
        child: _text('$value', 17, weight: _bold, center: true),
      ),
      IconButton(
        tooltip: 'Increase',
        onPressed: value >= max ? null : () => change(value + 1),
        icon: const Icon(LucideIcons.plus),
        color: c.accent,
        iconSize: 18,
        visualDensity: VisualDensity.compact,
      ),
    ],
  ),
);

Widget _choice(
  BuildContext c,
  String title,
  String desc,
  bool selected,
  VoidCallback tap, {
  IconData? icon,
}) => _panel(
  Row(
    children: [
      if (icon != null) ...[
        Icon(icon, color: selected ? c.accent : c.muted, size: 24),
        _space,
      ],
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _text(title, 16.5, weight: _bold),
            const SizedBox(height: 3),
            _text(desc, 14, color: c.muted),
          ],
        ),
      ),
      const SizedBox(width: 6),
      Icon(
        selected ? Icons.check_circle : Icons.radio_button_unchecked,
        color: selected ? c.accent : c.muted,
        size: 23,
      ),
    ],
  ),
  color: selected
      ? Color.alphaBlend(AppColors.primary.withValues(alpha: .13), c.card)
      : null,
  border: selected ? BorderSide(color: c.accent, width: 1.3) : null,
  padding: 15,
  tap: tap,
);

Widget _summary(BuildContext c, Habit h, String sub) => _panel(
  Row(
    children: [
      _badge(c, h),
      _space,
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _text(
              h.title.isEmpty ? 'New habit' : h.title,
              18,
              weight: _bold,
              lines: 2,
            ),
            const SizedBox(height: 3),
            _text(sub, 14, color: c.muted),
          ],
        ),
      ),
    ],
  ),
  padding: 16,
);

Future<DateTime?> _pickDate(
  BuildContext c,
  DateTime initial, {
  DateTime? min,
}) async {
  final picked = await showDatePicker(
    context: c,
    initialDate: initial,
    firstDate: min ?? DateTime(1900),
    lastDate: DateTime(2200, 12, 31),
  );
  return picked == null ? null : habitDay(picked);
}

Future<T?> _sheet<T>(BuildContext c, Widget child) => showModalBottomSheet<T>(
  context: c,
  isScrollControlled: true,
  backgroundColor: c.dark ? const Color(0xFF19181B) : Colors.white,
  showDragHandle: true,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: child,
    ),
  ),
);

Future<bool> _save(BuildContext c, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } catch (error) {
    if (c.mounted) {
      AppMessenger.showError(c, switch (error) {
        HabitEditConflict() =>
          'This habit changed. Close and reopen Edit to load the latest version.',
        HabitLogConflict(habitChanged: true) =>
          'This habit changed. Review the latest details and try again.',
        HabitLogConflict() =>
          'Progress changed. Review the latest check-in and try again.',
        _ => 'Couldn’t save. Check your connection and try again.',
      });
    }
    return false;
  }
}
