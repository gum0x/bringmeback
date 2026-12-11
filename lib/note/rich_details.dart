import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'paper.dart';

/// A task's details are plain text with a little Markdown, so they sync as one text field and read
/// well on a device that only shows plain text:
///
/// - `- [ ] step` and `- [x] step` are checklist items, to split a goal into smaller steps;
/// - `- item` and `* item` are bullets;
/// - `[label](https://…)` and bare `https://…` or `www.…` addresses are links.
///
/// Everything else is shown as written.

/// One line of the details, as shown.
sealed class DetailLine {
  /// The line of the text it comes from, counted from 0.
  final int line;
  final String text;

  const DetailLine(this.line, this.text);
}

class CheckLine extends DetailLine {
  final bool checked;

  const CheckLine(super.line, super.text, {required this.checked});
}

class BulletLine extends DetailLine {
  const BulletLine(super.line, super.text);
}

class TextLine extends DetailLine {
  const TextLine(super.line, super.text);
}

final _check = RegExp(r'^(\s*[-*+]\s+)\[([ xX])\](\s|$)');
final _bullet = RegExp(r'^\s*[-*+]\s+');

/// The lines of [details], with blank lines at the start and end left out.
List<DetailLine> parseDetails(String details) {
  final lines = details.split('\n');
  final out = <DetailLine>[];
  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i].trimRight();
    final check = _check.firstMatch(raw);
    if (check != null) {
      out.add(CheckLine(i, raw.substring(check.end).trim(),
          checked: check.group(2)!.toLowerCase() == 'x'));
      continue;
    }
    final bullet = _bullet.firstMatch(raw);
    if (bullet != null) {
      out.add(BulletLine(i, raw.substring(bullet.end).trim()));
      continue;
    }
    out.add(TextLine(i, raw));
  }
  while (out.isNotEmpty && out.first is TextLine && out.first.text.isEmpty) {
    out.removeAt(0);
  }
  while (out.isNotEmpty && out.last is TextLine && out.last.text.isEmpty) {
    out.removeLast();
  }
  return out;
}

/// [details] with the checklist item on [line] checked or unchecked. Any other line is left as is.
String setChecked(String details, int line, bool checked) {
  final lines = details.split('\n');
  if (line < 0 || line >= lines.length) return details;
  final match = _check.firstMatch(lines[line]);
  if (match == null) return details;
  final start = match.group(1)!.length;
  lines[line] = '${lines[line].substring(0, start)}[${checked ? 'x' : ' '}]'
      '${lines[line].substring(start + 3)}';
  return lines.join('\n');
}

/// How many checklist items of [details] are checked, and how many there are.
({int checked, int total}) checklistProgress(String details) {
  var checked = 0, total = 0;
  for (final line in parseDetails(details)) {
    if (line is CheckLine) {
      total++;
      if (line.checked) checked++;
    }
  }
  return (checked: checked, total: total);
}

/// A piece of a line: text, or a link to [url] when it is not null.
typedef DetailSpan = ({String text, Uri? url});

final _link = RegExp(
    r'\[([^\]\n]+)\]\(([^)\s]+)\)' // [label](url)
    r'|((?:https?://|www\.)[^\s<>()\[\]]+)', // a bare address
    caseSensitive: false);

/// Splits [text] into plain pieces and links. Only web and mail links are links: anything else,
/// such as a `javascript:` or `file:` address written by mistake or by another device, stays text.
List<DetailSpan> splitLinks(String text) {
  final out = <DetailSpan>[];
  var at = 0;
  for (final m in _link.allMatches(text)) {
    String label;
    String address;
    if (m.group(1) != null) {
      label = m.group(1)!;
      address = m.group(2)!;
    } else {
      address = m.group(3)!;
      // Punctuation at the end of a sentence is not part of the address.
      final trailing = RegExp(r'[.,;:!?]+$').firstMatch(address);
      if (trailing != null) address = address.substring(0, trailing.start);
      label = address;
    }
    final url = safeLink(address);
    if (url == null) continue;
    if (m.start > at) out.add((text: text.substring(at, m.start), url: null));
    out.add((text: label, url: url));
    at = m.start + (m.group(1) != null ? m.group(0)!.length : address.length);
  }
  if (at < text.length) out.add((text: text.substring(at), url: null));
  return out;
}

/// [address] as a link that is safe to open, or null: only http, https and mailto. An address that
/// starts with `www.` is opened over https.
Uri? safeLink(String address) {
  final withScheme = address.toLowerCase().startsWith('www.') ? 'https://$address' : address;
  final uri = Uri.tryParse(withScheme);
  if (uri == null) return null;
  return switch (uri.scheme.toLowerCase()) {
    'http' || 'https' when uri.host.isNotEmpty => uri,
    'mailto' when uri.path.isNotEmpty => uri,
    _ => null,
  };
}

/// Opens [url] outside the app: in a new browser tab on the web, the browser or mail app elsewhere.
Future<void> openLink(Uri url) async {
  if (safeLink(url.toString()) == null) return;
  try {
    await launchUrl(url, mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank');
  } on PlatformException {
    // Nothing on this device opens it; nothing more to do.
  }
}

/// A task's details, with checklist items that can be checked off and links that open.
///
/// With [maxLines], only that many lines show, followed by how many more there are. [onChanged] is
/// called with the new text when a checklist item is checked or unchecked; without it the items
/// are read-only.
class RichDetails extends StatefulWidget {
  final String details;
  final int? maxLines;
  final TextStyle? style;
  final ValueChanged<String>? onChanged;

  const RichDetails(this.details, {super.key, this.maxLines, this.style, this.onChanged});

  @override
  State<RichDetails> createState() => _RichDetailsState();
}

class _RichDetailsState extends State<RichDetails> {
  final _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  Widget _text(String text, TextStyle? style, Color linkColor, {bool struck = false}) {
    final spans = <InlineSpan>[
      for (final piece in splitLinks(text))
        if (piece.url == null)
          TextSpan(text: piece.text)
        else
          TextSpan(
            text: piece.text,
            style: TextStyle(
                color: linkColor, decoration: TextDecoration.underline, decorationColor: linkColor),
            mouseCursor: SystemMouseCursors.click,
            semanticsLabel: '${piece.text}, link',
            recognizer:
                (TapGestureRecognizer()..onTap = () => openLink(piece.url!)).also(_recognizers.add),
          ),
    ];
    return Text.rich(
      TextSpan(children: spans),
      style: struck
          ? style?.copyWith(
              decoration: TextDecoration.lineThrough,
              decorationColor: style.color,
            )
          : style,
    );
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final colors = NoteColors.of(context);
    final theme = Theme.of(context);
    final style = widget.style ?? theme.textTheme.bodyMedium?.copyWith(color: colors.faded);
    final linkColor =
        theme.brightness == Brightness.dark ? const Color(0xFF9EC5FF) : const Color(0xFF1A4FA0);
    final lines = parseDetails(widget.details);
    final max = widget.maxLines;
    final shown = max == null || lines.length <= max ? lines : lines.take(max).toList();
    final hidden = lines.length - shown.length;
    final progress = checklistProgress(widget.details);

    Widget row(DetailLine line) => switch (line) {
          CheckLine() => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  height: 24,
                  child: Checkbox(
                    key: ValueKey('detail-check-${line.line}'),
                    value: line.checked,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: BorderSide(color: colors.faded, width: 1.4),
                    semanticLabel: line.text,
                    onChanged: widget.onChanged == null
                        ? null
                        : (value) => widget
                            .onChanged!(setChecked(widget.details, line.line, value ?? false)),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: _text(line.text, style, linkColor, struck: line.checked),
                  ),
                ),
              ],
            ),
          BulletLine() => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text('•', textAlign: TextAlign.center, style: style),
                ),
                const SizedBox(width: 4),
                Expanded(child: _text(line.text, style, linkColor)),
              ],
            ),
          TextLine() =>
            line.text.isEmpty ? const SizedBox(height: 6) : _text(line.text, style, linkColor),
        };

    return Column(
      key: const Key('taskDetails'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in shown)
          Padding(padding: const EdgeInsets.symmetric(vertical: 1), child: row(line)),
        if (hidden > 0 || (max != null && progress.total > 0))
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              [
                if (hidden > 0) '+$hidden more',
                if (progress.total > 0) '${progress.checked} of ${progress.total} steps done',
              ].join(' · '),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: colors.faded, fontStyle: FontStyle.italic),
            ),
          ),
      ],
    );
  }
}

extension<T> on T {
  T also(void Function(T) f) {
    f(this);
    return this;
  }
}

/// Continues a list when Enter is pressed at the end of a checklist item or bullet: the new line
/// starts with an empty item of the same kind. Enter on an empty item ends the list instead.
class ListContinuationFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final cursor = newValue.selection.baseOffset;
    // Only a single newline typed at a collapsed cursor.
    if (!newValue.selection.isCollapsed ||
        cursor <= 0 ||
        newValue.text.length != oldValue.text.length + 1 ||
        newValue.text[cursor - 1] != '\n') {
      return newValue;
    }
    final text = newValue.text;
    final lineStart = text.lastIndexOf('\n', cursor - 2) + 1;
    final previous = text.substring(lineStart, cursor - 1);
    final check = _check.firstMatch(previous);
    final bullet = _bullet.firstMatch(previous);
    final String prefix;
    final int prefixLength;
    if (check != null) {
      prefix = '${check.group(1)}[ ] ';
      prefixLength = check.end;
    } else if (bullet != null) {
      prefix = bullet.group(0)!;
      prefixLength = bullet.end;
    } else {
      return newValue;
    }
    if (previous.substring(prefixLength).trim().isEmpty) {
      // An empty item: Enter ends the list and leaves a blank line.
      final ended = text.replaceRange(lineStart, cursor, '');
      return TextEditingValue(text: ended, selection: TextSelection.collapsed(offset: lineStart));
    }
    final continued = text.replaceRange(cursor, cursor, prefix);
    return TextEditingValue(
        text: continued, selection: TextSelection.collapsed(offset: cursor + prefix.length));
  }
}

/// Turns the line under the cursor of [controller] into a checklist item, or back into plain text
/// when it already is one.
void toggleChecklistLine(TextEditingController controller) {
  final value = controller.value;
  final text = value.text;
  final cursor = value.selection.isValid ? value.selection.baseOffset : text.length;
  final lineStart = cursor <= 0 ? 0 : text.lastIndexOf('\n', cursor - 1) + 1;
  final lineEnd = text.indexOf('\n', lineStart) < 0 ? text.length : text.indexOf('\n', lineStart);
  final line = text.substring(lineStart, lineEnd);
  final check = _check.firstMatch(line);
  final String replaced;
  if (check != null) {
    replaced = line.substring(check.end);
  } else {
    final bullet = _bullet.firstMatch(line);
    replaced = '- [ ] ${bullet == null ? line.trimLeft() : line.substring(bullet.end)}';
  }
  controller.value = TextEditingValue(
    text: text.replaceRange(lineStart, lineEnd, replaced),
    selection: TextSelection.collapsed(offset: lineStart + replaced.length),
  );
}

/// Wraps the selection of [controller] in a `[label](https://)` link, or writes an empty one, and
/// selects the address to type or paste over.
void insertLink(TextEditingController controller) {
  final value = controller.value;
  final text = value.text;
  final selection =
      value.selection.isValid ? value.selection : TextSelection.collapsed(offset: text.length);
  final selected = selection.textInside(text);
  final asAddress = safeLink(selected.trim()) != null;
  final label = selected.isEmpty || asAddress ? 'link' : selected;
  final address = asAddress ? selected.trim() : 'https://';
  final link = '[$label]($address)';
  final addressStart = selection.start + label.length + 3;
  controller.value = TextEditingValue(
    text: text.replaceRange(selection.start, selection.end, link),
    selection: asAddress
        ? TextSelection(
            baseOffset: selection.start + 1, extentOffset: selection.start + 1 + label.length)
        : TextSelection(baseOffset: addressStart, extentOffset: addressStart + address.length),
  );
}
