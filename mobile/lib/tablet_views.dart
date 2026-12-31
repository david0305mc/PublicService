part of 'main.dart';

// Use the app window, including in Android split screen. A rotated phone
// keeps its bottom navigation even when the long side exceeds 900 dp.
bool _isTablet(BuildContext context) =>
    MediaQuery.sizeOf(context).shortestSide >= 600;
bool _twoPanes(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return _isTablet(context) &&
      size.width >= 960 &&
      size.width >= 780 * MediaQuery.textScalerOf(context).scale(1);
}

class _TabletPair extends StatelessWidget {
  const _TabletPair({required this.left, required this.right});
  final Widget left, right;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(child: left),
      const VerticalDivider(width: 1, indent: 10, endIndent: 14),
      Expanded(child: right),
    ],
  );
}
