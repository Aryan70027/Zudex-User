// Renders the outlined secondary action button styling for the app.
import 'package:flutter/material.dart';

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final baseStyle = Theme.of(context).outlinedButtonTheme.style;
    final buttonStyle = (baseStyle ?? const ButtonStyle()).copyWith(
      minimumSize: const WidgetStatePropertyAll<Size>(Size.fromHeight(52)),
      alignment: Alignment.center,
    );
    return OutlinedButton(
      style: buttonStyle,
      onPressed: onPressed,
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}
