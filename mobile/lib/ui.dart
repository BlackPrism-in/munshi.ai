import 'package:flutter/material.dart';

import 'i18n.dart';
import 'store.dart';
import 'theme.dart';

/// Shared "Calm paper" building blocks, matching the web app's dashboard (docs/design-system.md → Patterns).

/// Initials circle that starts every row about a person.
class Initials extends StatelessWidget {
  const Initials(this.name, {super.key, this.size = 40});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.mc;
    final ch = name.trim().isEmpty ? '?' : name.trim().substring(0, 1).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.brandTint, shape: BoxShape.circle),
      child: Text(ch, style: TextStyle(color: c.brand, fontWeight: FontWeight.w700, fontSize: size * .4)),
    );
  }
}

/// The money card: two big figures led by a dot in their money colour, and a bar showing the split.
class MoneyHero extends StatelessWidget {
  const MoneyHero({super.key, required this.get, required this.give, this.onReport});
  final double get, give;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final c = context.mc;
    final total = get + give;
    Widget fig(String label, String en, double v, Color col) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Flexible(child: Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: c.ink))),
          ]),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(rupees(v), style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: col, letterSpacing: -.5,
                fontFeatures: const [FontFeature.tabularFigures()])),
          ),
          // English hint under a non-English label, like the web (hidden in English, where it would repeat)
          if (lang != 'en') Text(en, style: TextStyle(fontSize: 12, color: c.muted)),
        ]);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: fig(tr('Aapko milenge'), 'You will get', get, c.recv)),
            const SizedBox(width: 16),
            Expanded(child: fig(tr('Aapko dene hain'), 'You will give', give, c.pay)),
          ]),
          const SizedBox(height: 14),
          Semantics(
            label: '${tr('Aapko milenge')} ${rupees(get)}, ${tr('Aapko dene hain')} ${rupees(give)}',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 6,
                child: total <= 0
                    ? ColoredBox(color: c.line)
                    // stretch: an empty ColoredBox in a Row otherwise shrinks to zero height and the bar disappears
                    : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (get > 0) Expanded(flex: (get / total * 1000).round().clamp(1, 1000), child: ColoredBox(color: c.recv)),
                        if (give > 0) Expanded(flex: (give / total * 1000).round().clamp(1, 1000), child: ColoredBox(color: c.pay)),
                      ]),
              ),
            ),
          ),
          if (onReport != null)
            Align(alignment: Alignment.centerRight, child: TextButton(onPressed: onReport, child: Text(tr('Report dekho →')))),
        ]),
      ),
    );
  }
}

/// One card split into cells by hairlines (today's numbers).
class StatStrip extends StatelessWidget {
  const StatStrip(this.cells, {super.key});
  final List<(String label, String value, Color? color)> cells;
  @override
  Widget build(BuildContext context) {
    final c = context.mc;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(children: [
          for (var i = 0; i < cells.length; i++) ...[
            if (i > 0) VerticalDivider(width: 1, color: c.line),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(cells[i].$1, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(cells[i].$2, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cells[i].$3 ?? c.ink,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                  ),
                ]),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// WhatsApp "Remind" pill.
class WaPill extends StatelessWidget {
  const WaPill({super.key, required this.onPressed, this.label});
  final VoidCallback onPressed;
  final String? label;
  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: context.mc.wa,
          foregroundColor: context.mc.onWa,
          minimumSize: const Size(64, 36),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          tapTargetSize: MaterialTapTargetSize.padded, // keeps a 48 px touch area around the 36 px pill
        ),
        child: Text(label ?? tr('Remind')),
      );
}

/// "due" chip for overdue people.
class DueChip extends StatelessWidget {
  const DueChip({super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: context.mc.accent, borderRadius: BorderRadius.circular(99)),
        child: Text(tr('due'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF1B1F1D))),
      );
}

/// [StatStrip] laid out in rows of [columns]: one card, cells split by hairlines.
class StatGrid extends StatelessWidget {
  const StatGrid(this.cells, {super.key, this.columns = 2});
  final List<(String label, String value, Color? color)> cells;
  final int columns;
  @override
  Widget build(BuildContext context) {
    final c = context.mc;
    final rows = <List<(String, String, Color?)>>[
      for (var i = 0; i < cells.length; i += columns) cells.sublist(i, (i + columns).clamp(0, cells.length)),
    ];
    Widget cell((String, String, Color?)? x) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: x == null
                ? const SizedBox.shrink()
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(x.$1, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(x.$2, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: x.$3 ?? c.ink,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                    ),
                  ]),
          ),
        );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) Divider(height: 1, color: c.line),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < columns; i++) ...[
                if (i > 0) VerticalDivider(width: 1, color: c.line),
                cell(i < rows[r].length ? rows[r][i] : null),
              ],
            ]),
          ),
        ],
      ]),
    );
  }
}
