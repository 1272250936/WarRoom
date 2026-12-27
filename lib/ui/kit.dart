import 'dart:async';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../data/backend.dart';
import '../data/models.dart';
import '../format.dart';
import 'icon_paths.dart';
import 'theme.dart';

// ---------- icons, art, text ----------
class Ic extends StatelessWidget {
  const Ic(this.name, {super.key, this.size = 22, this.color, this.width = 2});
  final String name;
  final double size, width;
  final Color? color;
  @override
  Widget build(BuildContext context) => SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="$width" stroke-linecap="round" stroke-linejoin="round">${iconPaths[name] ?? iconPaths['star']}</svg>',
    width: size,
    height: size,
    excludeFromSemantics: true,
    colorFilter: ColorFilter.mode(
      color ?? DefaultTextStyle.of(context).style.color ?? context.c.ink,
      BlendMode.srcIn,
    ),
  );
}

class Art extends StatelessWidget {
  const Art(this.name, {super.key, this.height});
  final String name;
  final double? height;
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/art/$name.webp',
    height: height,
    excludeFromSemantics: true,
    cacheHeight: height == null
        ? null
        : (height! * MediaQuery.devicePixelRatioOf(context)).round(),
  );
}

class T extends StatelessWidget {
  const T(
    this.text, {
    super.key,
    this.size = 17,
    this.w = 400,
    this.color,
    this.height = 1.25,
    this.lines,
    this.align,
    this.spacing,
  });
  const T.title(this.text, {super.key, this.color, this.lines, this.align})
    : size = 36,
      w = 600,
      height = 1.05,
      spacing = -0.9;
  const T.sub(
    this.text, {
    super.key,
    this.color,
    this.lines,
    this.align,
    this.size = 14.5,
  }) : w = 400,
       height = 1.25,
       spacing = null;
  final String text;
  final double size, height;
  final double? spacing;
  final int w;
  final Color? color;
  final int? lines;
  final TextAlign? align;
  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: lines,
    textAlign: align,
    overflow: lines == null ? null : TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: size,
      height: height,
      letterSpacing: spacing,
      color: color,
      fontWeight: w == 600
          ? FontWeight.w600
          : w == 500
          ? FontWeight.w500
          : FontWeight.w400,
    ),
  );
}

/// How each event looks: its 3D icon and tint.
(String, Tint) eventLook(String name) {
  final n = name.toLowerCase();
  bool has(List<String> l) => l.any(n.contains);
  if (has(['marathon', 'run'])) return ('medal', Tint.violet);
  if (has(['elimin', 'audition'])) return ('mic', Tint.coral);
  if (has(['sport', 'cricket', 'football'])) return ('ball', Tint.sky);
  if (has(['fest'])) return ('star', Tint.pink);
  return ('cup', Tint.yellow);
}

Tint permTint(PermStatus s) =>
    const [Tint.violet, Tint.yellow, Tint.mint, Tint.coral][s.index];
Tint sponTint(SponStatus s) =>
    const [Tint.mint, Tint.yellow, Tint.violet, Tint.grey][s.index];
Tint prTint(String type) =>
    const {
      'Reel': Tint.pink,
      'Story': Tint.orange,
      'Post': Tint.sky,
      'Banner': Tint.violet,
      'Shout-out': Tint.coral,
    }[type] ??
    Tint.yellow;
String prIcon(String type) =>
    const {
      'Reel': 'reel',
      'Story': 'story',
      'Post': 'post',
      'Banner': 'flag',
      'Shout-out': 'pr',
    }[type] ??
    'star';
Tint roleTint(Role r) => const [
  Tint.yellow,
  Tint.violet,
  Tint.sky,
  Tint.pink,
  Tint.mint,
  Tint.orange,
  Tint.coral,
][r.index];

// ---------- touch ----------
/// Everything that can be tapped: shrinks a little, and is at least 44 high.
class Tap extends StatefulWidget {
  const Tap({
    super.key,
    required this.child,
    this.onTap,
    this.label,
    this.scale = 0.97,
    this.selected,
    this.min = 44,
    this.button = true,
  });
  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final double scale, min;
  final bool? selected;
  final bool button;
  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool down = false;
  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: widget.button && widget.onTap != null,
      selected: widget.selected,
      label: widget.label,
      enabled: widget.onTap != null,
      excludeSemantics: widget.label != null,
      onTap: widget.label != null ? widget.onTap : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: widget.onTap == null
            ? null
            : (_) => setState(() => down = true),
        onTapUp: (_) => setState(() => down = false),
        onTapCancel: () => setState(() => down = false),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.min),
          child: AnimatedScale(
            scale: down && !still ? widget.scale : 1,
            duration: const Duration(milliseconds: 140),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class RoundButton extends StatelessWidget {
  const RoundButton(
    this.icon, {
    super.key,
    required this.label,
    this.onTap,
    this.solid = false,
    this.fill,
    this.color,
    this.text,
  });
  final String icon, label;
  final VoidCallback? onTap;
  final bool solid;
  final Color? fill, color;
  final String? text;
  @override
  Widget build(BuildContext context) {
    final fg = color ?? (solid ? context.c.btnText : context.c.ink);
    return Tap(
      label: label,
      onTap: onTap,
      scale: 0.94,
      child: Container(
        height: 46,
        width: text == null ? 46 : null,
        padding: text == null ? null : const EdgeInsets.fromLTRB(14, 0, 18, 0),
        alignment: text == null ? Alignment.center : null,
        decoration: BoxDecoration(
          color: fill ?? (solid ? context.c.btn : context.c.card),
          borderRadius: BorderRadius.circular(23),
        ),
        child: text == null
            ? Ic(icon, color: fg)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Ic(icon, color: fg, size: 20),
                  const SizedBox(width: 8),
                  T(text!, w: 500, color: fg),
                ],
              ),
      ),
    );
  }
}

class BigButton extends StatelessWidget {
  const BigButton(
    this.text, {
    super.key,
    this.onTap,
    this.quiet = false,
    this.danger = false,
    this.icon,
    this.busy = false,
  });
  final String text;
  final VoidCallback? onTap;
  final bool quiet, danger, busy;
  final String? icon;
  @override
  Widget build(BuildContext context) {
    final soft = quiet || danger,
        fg = danger
            ? context.c.danger
            : soft
            ? context.c.ink
            : context.c.btnText;
    return Opacity(
      opacity: onTap == null && !busy ? 0.35 : 1,
      child: Tap(
        onTap: busy ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: soft ? context.c.card : context.c.btn,
            borderRadius: BorderRadius.circular(29),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy) ...[
                Spin(color: fg),
                const SizedBox(width: 10),
              ] else if (icon != null) ...[
                Ic(icon!, color: fg),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: T(
                  text,
                  size: 18,
                  w: 600,
                  color: fg,
                  align: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Spin extends StatelessWidget {
  const Spin({super.key, this.color, this.size = 20});
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CircularProgressIndicator(
      strokeWidth: 2.5,
      color: color ?? context.c.ink,
      semanticsLabel: 'Working',
    ),
  );
}

/// A quiet text button, for archive, remove and the like.
class TextLink extends StatelessWidget {
  const TextLink(
    this.text, {
    super.key,
    required this.onTap,
    this.danger = true,
  });
  final String text;
  final VoidCallback onTap;
  final bool danger;
  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    min: 52,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: T(
        text,
        w: 500,
        align: TextAlign.center,
        color: danger ? context.c.danger : context.c.mut,
      ),
    ),
  );
}

// ---------- rows and cards ----------
class Box extends StatelessWidget {
  const Box({
    super.key,
    required this.child,
    this.pad = EdgeInsets.zero,
    this.radius = 24,
    this.color,
  });
  final Widget child;
  final EdgeInsets pad;
  final double radius;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: pad,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: color ?? context.c.card,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: child,
  );
}

/// Rows together in one card, with thin dividers.
class Group extends StatelessWidget {
  const Group(this.rows, {super.key});
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) => Box(
    child: Column(
      children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) Container(height: 1, color: context.c.fill),
          r,
        ],
      ],
    ),
  );
}

class Tile extends StatelessWidget {
  const Tile(
    this.tint, {
    super.key,
    this.art,
    this.icon,
    this.text,
    this.size = 46,
  });
  final Tint tint;
  final String? art, icon, text;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: context.c.tile(tint),
      borderRadius: BorderRadius.circular(size * 0.326),
    ),
    child: art != null
        ? Art(art!, height: size * 0.74)
        : icon != null
        ? Ic(icon!, color: context.c.ink)
        : MediaQuery.withNoTextScaling(child: T(text ?? '', size: 15, w: 600)),
  );
}

class RowItem extends StatelessWidget {
  const RowItem({
    super.key,
    this.lead,
    required this.title,
    this.sub,
    this.dot,
    this.under,
    this.right,
    this.onTap,
    this.big = true,
    this.whole = false,
  });

  /// Shows a long title in full.
  final bool whole;
  final Widget? lead, right, under;
  final String title;
  final String? sub;
  final Tint? dot;
  final VoidCallback? onTap;
  final bool big;
  @override
  Widget build(BuildContext context) {
    // With large text the date or amount goes under the title, so words stay whole.
    final below =
        right != null &&
        right is! Ic &&
        right is! RoundButton &&
        MediaQuery.textScalerOf(context).scale(100) > 125;
    return Tap(
      onTap: onTap,
      scale: 0.985,
      min: 62,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            if (lead != null) ...[lead!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  T(
                    title,
                    w: big ? 600 : 500,
                    height: 1.18,
                    lines: whole ? null : 3,
                  ),
                  if (sub != null && sub!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: dot == null
                          ? T.sub(sub!, color: context.c.mut)
                          : Dot(dot!, sub!),
                    ),
                  ?under,
                  if (below)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: right!,
                    ),
                ],
              ),
            ),
            if (right != null && !below) ...[const SizedBox(width: 10), right!],
          ],
        ),
      ),
    );
  }
}

class Dot extends StatelessWidget {
  const Dot(this.tint, this.text, {super.key, this.lines});
  final Tint tint;
  final String text;
  final int? lines;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          color: context.c.dot(tint),
          shape: BoxShape.circle,
        ),
      ),
      const SizedBox(width: 7),
      Flexible(
        child: T.sub(text, color: context.c.mut, lines: lines),
      ),
    ],
  );
}

class Chp extends StatelessWidget {
  const Chp(this.text, {super.key, this.late = false, this.onHeader = false});
  Chp.due(DateTime d, {super.key, this.onHeader = false})
    : text = dueLabel(d),
      late = daysLeft(d) < 0;
  final String text;
  final bool late, onHeader;
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 11, vertical: onHeader ? 6 : 4.5),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      color: onHeader
          ? Colors.white.withValues(alpha: late ? 1 : 0.6)
          : late
          ? context.c.lateBg
          : context.c.fill,
    ),
    child: T(
      text,
      size: onHeader ? 16 : 14.5,
      w: 500,
      color: onHeader
          ? (late ? Pal.light.lateText : Pal.onViolet)
          : late
          ? context.c.lateText
          : context.c.ink,
    ),
  );
}

class Tick extends StatelessWidget {
  const Tick({super.key, this.label = 'Done'});
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color.lerp(context.c.card, Tint.mint.color, 0.55),
        shape: BoxShape.circle,
      ),
      child: Ic('ok', size: 16, width: 3, color: context.c.ink),
    ),
  );
}

class Head extends StatelessWidget {
  const Head(this.title, {super.key, this.button});
  final String title;
  final Widget? button;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 46),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Semantics(header: true, child: T.title(title)),
              ),
            ),
          ),
          if (button != null) ...[const SizedBox(width: 10), button!],
        ],
      ),
    ),
  );
}

class Section extends StatelessWidget {
  const Section(
    this.title, {
    super.key,
    this.action,
    this.onTap,
    this.top = 22,
  });
  final String title;
  final String? action;
  final VoidCallback? onTap;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(2, top, 0, onTap != null ? 5 : 10),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: T(title, size: 21, w: 600, height: 1.2, spacing: -0.3),
          ),
        ),
        if (action != null)
          Tap(
            onTap: onTap,
            min: onTap == null ? 0 : 44,
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: context.c.card,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: T(action!, size: 16, w: 500, height: 1.2),
              ),
            ),
          ),
      ],
    ),
  );
}

class Empty extends StatelessWidget {
  const Empty(this.art, this.text, {super.key});
  final String art, text;
  @override
  Widget build(BuildContext context) => Box(
    radius: 26,
    pad: const EdgeInsets.fromLTRB(20, 24, 20, 24),
    child: Column(
      children: [
        Art(art, height: 96),
        const SizedBox(height: 10),
        T(text, size: 20, w: 600, align: TextAlign.center),
      ],
    ),
  );
}

class Segments<V> extends StatelessWidget {
  const Segments(this.options, this.value, this.onPick, {super.key});
  final Map<V, String> options;
  final V value;
  final ValueChanged<V> onPick;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: context.c.fill,
      borderRadius: BorderRadius.circular(26),
    ),
    child: Row(
      children: [
        for (final e in options.entries)
          Expanded(
            child: Tap(
              selected: e.key == value,
              onTap: () => onPick(e.key),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: e.key == value ? context.c.btn : null,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: T(
                    e.value,
                    size: 16,
                    w: 500,
                    color: e.key == value ? context.c.btnText : context.c.ink,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Number buttons that filter a list. Tapping the chosen one clears the filter.
class Counts<V> extends StatelessWidget {
  const Counts(this.items, this.value, this.onPick, {super.key});
  final List<(V, int, String)> items;
  final V? value;
  final ValueChanged<V?> onPick;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        for (final (i, (v, n, label)) in items.indexed) ...[
          if (i > 0) SizedBox(width: items.length > 3 ? 6 : 8),
          Expanded(
            child: Tap(
              selected: v == value,
              onTap: () => onPick(v == value ? null : v),
              child: Container(
                padding: const EdgeInsets.fromLTRB(2, 11, 2, 11),
                decoration: BoxDecoration(
                  color: v == value ? context.c.btn : context.c.card,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  children: [
                    T(
                      '$n',
                      size: 26,
                      w: 600,
                      height: 1.1,
                      color: v == value ? context.c.btnText : null,
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: T(
                        label,
                        size: items.length > 3 ? 13 : 14,
                        spacing: items.length > 3 ? -0.2 : 0,
                        color: v == value ? context.c.btnText : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

class Fact {
  const Fact(this.label, this.value, {this.wide = false});
  final String label, value;
  final bool wide;
}

/// A search field with a cross to empty it.
class SearchBox extends StatefulWidget {
  const SearchBox(
    this.value,
    this.label,
    this.onChanged, {
    super.key,
    this.autofocus = false,
  });
  final String value, label;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  late final c = TextEditingController(text: widget.value);
  @override
  void didUpdateWidget(SearchBox old) {
    super.didUpdateWidget(old);
    if (widget.value != c.text) c.text = widget.value;
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 56),
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.only(left: 18, right: 6),
    decoration: BoxDecoration(
      color: context.c.card,
      borderRadius: BorderRadius.circular(28),
    ),
    child: Row(
      children: [
        const Ic('find'),
        const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            label: widget.label,
            child: TextField(
              controller: c,
              autofocus: widget.autofocus,
              autocorrect: false,
              textInputAction: TextInputAction.search,
              onChanged: widget.onChanged,
              onTapOutside: (_) => FocusScope.of(context).unfocus(),
              style: TextStyle(fontSize: 18, color: context.c.ink),
              decoration: InputDecoration.collapsed(
                hintText: 'Search',
                hintStyle: TextStyle(color: context.c.mut),
              ),
            ),
          ),
        ),
        if (widget.value.isNotEmpty)
          Tap(
            label: 'Clear search',
            onTap: () => widget.onChanged(''),
            child: const SizedBox(
              width: 44,
              height: 44,
              child: Center(child: Ic('x', size: 20)),
            ),
          ),
      ],
    ),
  );
}

/// Small facts in one card, two to a line.
class Facts extends StatelessWidget {
  const Facts(this.facts, {super.key, this.columns = 2, this.last});
  final List<Fact> facts;
  final int columns;
  final Widget? last;
  @override
  Widget build(BuildContext context) {
    final columns =
            this.columns == 2 &&
                MediaQuery.textScalerOf(context).scale(100) > 125
            ? 1
            : this.columns,
        lines = <List<Fact>>[];
    for (final f in facts) {
      (f.wide ||
              lines.isEmpty ||
              lines.last.first.wide ||
              lines.last.length == columns)
          ? lines.add([f])
          : lines.last.add(f);
    }
    return Box(
      pad: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final l in lines)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final f in l)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          T.sub(f.label, color: context.c.mut),
                          const SizedBox(height: 1),
                          columns > 2 && !f.wide
                              ? FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: T(
                                    f.value,
                                    size: 18,
                                    w: 600,
                                    height: 1.2,
                                  ),
                                )
                              : T(f.value, size: 18, w: 600, height: 1.2),
                        ],
                      ),
                    ),
                  ),
                if (!l.first.wide)
                  for (var i = l.length; i < columns; i++) const Spacer(),
              ],
            ),
          ?last,
        ],
      ),
    );
  }
}

class Bar extends StatelessWidget {
  const Bar(this.part, {super.key, this.height = 9, this.over = false});
  final double part, height;
  final bool over;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(5),
    child: Container(
      height: height,
      color: context.c.ink.withValues(alpha: 0.13),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: part.clamp(0, 1),
        heightFactor: 1,
        child: Container(
          decoration: BoxDecoration(
            color: over ? context.c.danger : context.c.ink,
            borderRadius: BorderRadius.circular(5),
          ),
        ),
      ),
    ),
  );
}

/// To get, In process, Approved. Or To do, Doing, Posted.
class Steps extends StatelessWidget {
  const Steps(
    this.labels,
    this.at, {
    super.key,
    this.onTap,
    this.rejected = false,
  });
  final List<String> labels;
  final int at;
  final ValueChanged<int>? onTap;
  final bool rejected;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        for (final (i, l) in labels.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Builder(
              builder: (context) {
                final no = rejected && i == 2,
                    now = !no && i == at,
                    done = i < at || now && i == 2,
                    c = context.c,
                    fg = no
                        ? Pal.onViolet
                        : now
                        ? c.btnText
                        : i < at
                        ? c.ink
                        : c.mut;
                return Tap(
                  selected: now || no,
                  onTap: onTap == null || now || no ? null : () => onTap!(i),
                  child: Container(
                    height: 52,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: no
                          ? Tint.coral.color
                          : now
                          ? c.btn
                          : i < at
                          ? c.fill
                          : c.card,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (no || done) ...[
                            Ic(no ? 'x' : 'ok', size: 17, width: 3, color: fg),
                            const SizedBox(width: 5),
                          ],
                          T(no ? 'Rejected' : l, size: 16, w: 500, color: fg),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    ),
  );
}

/// The violet card at the top: countdown and total balance.
class Hero0 extends StatelessWidget {
  const Hero0({
    super.key,
    required this.art,
    required this.child,
    this.artHeight = 128,
  });
  final String art;
  final Widget child;
  final double artHeight;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(
      color: Pal.violet,
      borderRadius: BorderRadius.circular(30),
    ),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(right: 12, top: -8, child: Art(art, height: artHeight)),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Pal.onViolet),
            child: child,
          ),
        ),
      ],
    ),
  );
}

/// The large violet header of a detail page.
class DetailHead extends StatelessWidget {
  const DetailHead({
    super.key,
    required this.child,
    this.art,
    this.chip,
    this.min = 226,
  });
  final Widget child;
  final String? art;
  final Widget? chip;
  final double min;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(minHeight: top + min),
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: Pal.violet,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(38)),
      ),
      child: Stack(
        children: [
          if (art != null)
            Positioned(right: 12, top: top + 46, child: Art(art!, height: 140)),
          Padding(
            padding: EdgeInsets.fromLTRB(20, top + 66, 20, 24),
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Pal.onViolet),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: min - 90),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (chip != null) ...[
                      Padding(
                        padding: EdgeInsets.only(right: art == null ? 0 : 88),
                        child: FittedBox(fit: BoxFit.scaleDown, child: chip!),
                      ),
                      const SizedBox(height: 12),
                    ],
                    child,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A title in a detail header, kept clear of the 3D icon.
class HeadTitle extends StatelessWidget {
  const HeadTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    widthFactor: 0.64,
    alignment: Alignment.centerLeft,
    child: Semantics(
      header: true,
      child: T(text, size: 31, w: 600, height: 1.04, spacing: -0.7),
    ),
  );
}

/// An amount in a detail header, also kept clear of the icon.
class HeadAmount extends StatelessWidget {
  const HeadAmount(this.text, {super.key, this.clear = 88});
  final String text;
  final double clear;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(right: clear),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: T(text, size: 48, w: 600, height: 1.05, spacing: -1.8),
    ),
  );
}

/// A dashed box to add something.
class Drop extends StatelessWidget {
  const Drop(
    this.icon,
    this.text, {
    super.key,
    required this.onTap,
    this.top = 12,
  });
  final String icon, text;
  final VoidCallback? onTap;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top),
    child: Tap(
      onTap: onTap,
      child: CustomPaint(
        painter: _Dash(context.c.dash),
        child: Container(
          constraints: const BoxConstraints(minHeight: 70),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Ic(icon),
              const SizedBox(width: 9),
              Flexible(child: T(text, w: 500, lines: 2)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Dash extends CustomPainter {
  _Dash(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final m
        in (Path()..addRRect(
              RRect.fromRectAndRadius(
                (Offset.zero & s).deflate(1),
                const Radius.circular(24),
              ),
            ))
            .computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 11) {
        canvas.drawPath(m.extractPath(d, d + 6), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Dash old) => old.color != color;
}

// ---------- pages ----------
class _Slide<R> extends CupertinoPageRoute<R> {
  _Slide(this.still, {required super.builder});
  final bool still;
  @override
  Duration get transitionDuration =>
      still ? Duration.zero : const Duration(milliseconds: 400);
}

/// Pages slide in from the right, and can be swiped back.
Future<R?> push<R>(BuildContext context, Widget page) =>
    Navigator.of(context).push<R>(
      _Slide<R>(MediaQuery.disableAnimationsOf(context), builder: (_) => page),
    );

/// A pushed page: back button, title that appears on scroll, optional button, optional bottom bar.
class PushedPage extends StatefulWidget {
  const PushedPage({
    super.key,
    required this.title,
    required this.children,
    this.bottom,
    this.action,
    this.header = false,
    this.onRefresh,
    this.controller,
    this.dock,
    this.resizeToAvoidBottomInset = true,
  });
  final String title;
  final List<Widget> children;

  /// Main buttons, side by side.
  final List<Widget>? bottom;
  final Widget? dock, action;

  /// True when the first child is a [DetailHead].
  final bool header;
  final Future<void> Function()? onRefresh;
  final ScrollController? controller;
  final bool resizeToAvoidBottomInset;
  @override
  State<PushedPage> createState() => _PushedPageState();
}

class _PushedPageState extends State<PushedPage> {
  late final own = widget.controller ?? ScrollController();
  bool on = false;
  double dock = 0;
  final dockKey = GlobalKey();
  @override
  void initState() {
    super.initState();
    own.addListener(_scrolled);
  }

  void _scrolled() {
    final v = own.offset > 34;
    if (v != on) setState(() => on = v);
  }

  @override
  void dispose() {
    own.removeListener(_scrolled);
    if (widget.controller == null) own.dispose();
    super.dispose();
  }

  void _measure() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final h = dockKey.currentContext?.size?.height ?? 0;
    if (mounted && (h - dock).abs() > 1) setState(() => dock = h);
  });

  void _back() {
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).maybePop();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _measure();
    final safe = MediaQuery.paddingOf(context),
        dark = Theme.of(context).brightness == Brightness.dark,
        c = context.c;
    final kids = widget.header
        ? widget.children.skip(1).toList()
        : widget.children;
    final hasDock = widget.dock != null || (widget.bottom?.isNotEmpty ?? false);
    Widget list = ListView(
      controller: own,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(
        top: widget.header ? 0 : safe.top + 66,
        bottom: (hasDock ? dock : safe.bottom + 32),
      ),
      children: [
        if (widget.header) widget.children.first,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: kids,
          ),
        ),
      ],
    );
    if (widget.onRefresh != null)
      list = RefreshIndicator(
        onRefresh: widget.onRefresh!,
        color: c.btnText,
        backgroundColor: c.btn,
        edgeOffset: safe.top + 50,
        child: list,
      );
    return AnnotatedRegion(
      value: bars(dark && !(widget.header && !on)),
      child: Scaffold(
        resizeToAvoidBottomInset: widget.resizeToAvoidBottomInset,
        body: Stack(
          children: [
            Positioned.fill(child: list),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                color: on ? c.bg.withValues(alpha: 0.97) : null,
                padding: EdgeInsets.fromLTRB(16, safe.top + 4, 16, 6),
                child: Row(
                  children: [
                    RoundButton('back', label: 'Back', onTap: _back),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ExcludeSemantics(
                        child: AnimatedOpacity(
                          opacity: on ? 1 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: T(
                            widget.title,
                            w: 600,
                            lines: 1,
                            align: TextAlign.center,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    widget.action ?? const SizedBox(width: 46),
                  ],
                ),
              ),
            ),
            if (hasDock)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  key: dockKey,
                  padding: EdgeInsets.fromLTRB(16, 28, 16, safe.bottom + 14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, 0.32],
                      colors: [c.bg.withValues(alpha: 0), c.bg],
                    ),
                  ),
                  child:
                      widget.dock ??
                      Row(
                        children: [
                          for (final (i, b) in widget.bottom!.indexed) ...[
                            if (i > 0) const SizedBox(width: 10),
                            b is Flexible ? b : Expanded(child: b),
                          ],
                        ],
                      ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------- the short message at the top ----------
class _Note {
  _Note(this.text, this.undo);
  final String text;
  final Future<void> Function()? undo;
}

final _note = ValueNotifier<_Note?>(null);
Timer? _noteTimer;
void toast(String text, {Future<void> Function()? undo}) {
  if (text.isEmpty) return;
  _note.value = _Note(text, undo);
  _noteTimer?.cancel();
  _noteTimer = Timer(
    Duration(milliseconds: undo != null || text.length > 45 ? 5000 : 2800),
    hideToast,
  );
}

void hideToast() {
  _noteTimer?.cancel();
  _note.value = null;
}

/// Does something that can fail, and says in plain words how it went.
Future<bool> attempt(
  Future<void> Function() f, {
  String ok = '',
  Future<void> Function()? undo,
}) async {
  try {
    await f();
    toast(ok, undo: undo);
    return true;
  } catch (e) {
    toast(oops(e).message);
    return false;
  }
}

class ToastHost extends StatelessWidget {
  const ToastHost({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      child,
      Positioned(
        top: MediaQuery.paddingOf(context).top + 6,
        left: 16,
        right: 16,
        child: ValueListenableBuilder(
          valueListenable: _note,
          builder: (context, n, _) => AnimatedSwitcher(
            duration: Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 260,
            ),
            transitionBuilder: (w, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, -0.4),
                  end: Offset.zero,
                ).animate(a),
                child: w,
              ),
            ),
            child: n == null
                ? const SizedBox.shrink()
                : Center(
                    key: ValueKey(n),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Semantics(
                        liveRegion: true,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            color: context.c.bar,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x33000000),
                                blurRadius: 18,
                                offset: Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: T(
                                    n.text,
                                    size: 16,
                                    w: 500,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              if (n.undo != null)
                                Tap(
                                  onTap: () {
                                    hideToast();
                                    attempt(n.undo!);
                                  },
                                  child: Center(
                                    widthFactor: 1,
                                    heightFactor: 1,
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 14),
                                      child: T(
                                        'Undo',
                                        size: 16,
                                        w: 600,
                                        color: Tint.yellow.color,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    ],
  );
}

Future<void> copyText(String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  toast('Copied');
}
