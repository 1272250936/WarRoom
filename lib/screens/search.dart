import 'package:flutter/material.dart' hide Tab;
import '../data/store.dart';
import '../format.dart';
import '../ui/kit.dart';
import 'cards.dart';
import 'writer.dart';

/// Searches what this role can see, and nothing else.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final s = context.store, words = q.trim();
    bool has(List<Object?> f) => matches(words, f);
    final found =
        words.isEmpty
            ? const <Widget>[]
            : <Widget>[
              for (final p in s.perms)
                if (has([p.title, p.authority, s.eventNames(p)])) PermRow(p),
              for (final x in s.sponsors)
                if (has([x.name, x.contact, x.year])) SponRow(x),
              for (final r in s.prs)
                if (has([r.name, r.type, r.details, s.brand(r.sponsorId)]))
                  PrRow(r),
              for (final d in s.docs)
                if (has([d.title, d.kind.label])) DocRow(d),
            ];
    return PushedPage(
      title: 'Search',
      resizeToAvoidBottomInset: false,
      children: [
        SearchBox(
          q,
          'Search everything',
          (v) => setState(() => q = v),
          autofocus: true,
        ),
        if (words.isEmpty)
          const Empty('pass', 'What are you looking for?')
        else if (found.isEmpty)
          const Empty('ball', 'Nothing found')
        else
          Group(found),
      ],
    );
  }
}
