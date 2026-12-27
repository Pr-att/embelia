extension StringCasingExtension on String {
  String toTitleCase() => split(RegExp(' +'))
      .map((w) => w.isEmpty
          ? ''
          : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
      .join(' ');
}

/// 7.0 as '7', and 7.5 as '7.5'.
String trimNumber(num v) => v % 1 == 0 ? '${v.toInt()}' : '$v';
