import 'package:material_ui/material_ui.dart';

/// Shows a rating as five stars (read only).
class StarRating extends StatelessWidget {
  const StarRating({super.key, required this.rating, this.size = 18});

  /// 0 to 5. Halves are rounded to the nearest whole star.
  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    final filled = rating.round().clamp(0, 5);
    return Semantics(
      label: '$filled out of 5 stars',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 1; i <= 5; i++)
              Icon(
                i <= filled ? Icons.star_rounded : Icons.star_outline_rounded,
                size: size,
                color: Colors.amber.shade700,
              ),
          ],
        ),
      ),
    );
  }
}

/// Five tappable stars. `value` 0 means nothing chosen yet.
class StarPicker extends StatelessWidget {
  const StarPicker({super.key, required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            key: Key('star-$i'),
            tooltip: i == 1 ? '1 star' : '$i stars',
            iconSize: 40,
            color: Colors.amber.shade700,
            icon: Icon(i <= value ? Icons.star_rounded : Icons.star_outline_rounded),
            onPressed: () => onChanged(i),
          ),
      ],
    );
  }
}
