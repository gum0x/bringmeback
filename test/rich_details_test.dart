import 'package:bringmeback/note/rich_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parsing details', () {
    test('checklist items, bullets and text, by line', () {
      final lines = parseDetails('\nShip the release\n- [ ] Write notes\n- [x] Tag it\n* Ask Ana\n\n');
      expect(lines.map((l) => (l.runtimeType, l.line, l.text)), [
        (TextLine, 1, 'Ship the release'),
        (CheckLine, 2, 'Write notes'),
        (CheckLine, 3, 'Tag it'),
        (BulletLine, 4, 'Ask Ana'),
      ]);
      expect((lines[1] as CheckLine).checked, isFalse);
      expect((lines[2] as CheckLine).checked, isTrue);
    });

    test('plain text from before rich details reads as it was written', () {
      expect(parseDetails('Step one\nStep two').map((l) => l.text), ['Step one', 'Step two']);
      expect(parseDetails('Step one\nStep two').every((l) => l is TextLine), isTrue);
    });

    test('a checklist item is checked and unchecked, and nothing else changes', () {
      const details = 'Goal\n- [ ] One\n  - [X] Two\n- [ ] Three';
      expect(setChecked(details, 1, true), 'Goal\n- [x] One\n  - [X] Two\n- [ ] Three');
      expect(setChecked(details, 2, false), 'Goal\n- [ ] One\n  - [ ] Two\n- [ ] Three');
      // Not an item, or past the end: unchanged.
      expect(setChecked(details, 0, true), details);
      expect(setChecked(details, 9, true), details);
      expect(checklistProgress(details), (checked: 1, total: 3));
    });
  });

  group('links', () {
    test('Markdown links and bare addresses become links', () {
      final pieces = splitLinks('See [the spec](https://example.com/spec) and www.example.org.');
      expect(pieces.map((p) => (p.text, p.url?.toString())), [
        ('See ', null),
        ('the spec', 'https://example.com/spec'),
        (' and ', null),
        ('www.example.org', 'https://www.example.org'),
        ('.', null),
      ]);
    });

    test('only web and mail links open; anything else stays text', () {
      for (final unsafe in [
        '[x](javascript:alert(1))',
        '[x](file:///etc/passwd)',
        '[x](intent://scan)',
        '[x](data:text/html,hi)',
      ]) {
        expect(splitLinks(unsafe).every((p) => p.url == null), isTrue, reason: unsafe);
      }
      expect(safeLink('mailto:me@example.com'), isNotNull);
      expect(safeLink('http://example.com'), isNotNull);
      expect(safeLink('https://'), isNull);
    });
  });

  group('writing details', () {
    TextEditingValue type(String before, int at, {String typed = '\n'}) {
      final old = TextEditingValue(text: before, selection: TextSelection.collapsed(offset: at));
      final next = TextEditingValue(
          text: before.replaceRange(at, at, typed),
          selection: TextSelection.collapsed(offset: at + typed.length));
      return ListContinuationFormatter().formatEditUpdate(old, next);
    }

    test('Enter after a checklist item starts the next one, unchecked', () {
      final value = type('- [x] One', 9);
      expect(value.text, '- [x] One\n- [ ] ');
      expect(value.selection.baseOffset, value.text.length);
      expect(type('* Bullet', 8).text, '* Bullet\n* ');
    });

    test('Enter on an empty item ends the list', () {
      final value = type('- [ ] One\n- [ ] ', 16);
      expect(value.text, '- [ ] One\n');
      expect(value.selection.baseOffset, 10);
    });

    test('Enter after plain text is just a new line', () {
      expect(type('Plain', 5).text, 'Plain\n');
    });

    test('the checklist button turns the line into an item and back', () {
      final c = TextEditingController(text: 'Goal\nWrite notes');
      c.selection = const TextSelection.collapsed(offset: 8);
      toggleChecklistLine(c);
      expect(c.text, 'Goal\n- [ ] Write notes');
      toggleChecklistLine(c);
      expect(c.text, 'Goal\nWrite notes');
    });

    test('the link button wraps the selection, with the address selected to type over', () {
      final c = TextEditingController(text: 'Read the spec');
      c.selection = const TextSelection(baseOffset: 5, extentOffset: 13);
      insertLink(c);
      expect(c.text, 'Read [the spec](https://)');
      expect(c.selection.textInside(c.text), 'https://');
    });
  });
}
