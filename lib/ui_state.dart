import 'package:flutter/widgets.dart';
import 'data/models.dart';
import 'docs/doc.dart';

enum Tab { home, perms, finance, sponsors, pr, marathon, calls }
enum PermSort { date, event, status }

/// What is being spoken or typed on the Speak page, kept while the person looks elsewhere.
class Draft {
  Draft(this.kind, {this.permissionId, this.sponsorId, String? from, this.text = '', Map<String, int>? picks, required this.sigs}) : picks = picks ?? {}, from = from ?? sponsorId;
  final DocKind kind;
  final String? permissionId, sponsorId;
  /// The sponsor's page it was opened from. [sponsorId] can also be chosen on the Speak page.
  final String? from;
  /// The document already written from these words. Writing again puts the new text in the same document.
  String? docId;
  /// The words and the signatures it was written with.
  String wrote = '';
  /// Written, and the words not changed since.
  bool get written => docId != null && wrote == text.trim();
  List<Sig>? signed;
  String text;
  /// Deliverables for an MOU or a proposal: how many of each, by id.
  final Map<String, int> picks;
  List<Sig> sigs;
}

enum PermView { working, approved, rejected }

/// Which tab, filter and choice is showing. Cleared on logout.
class Ui extends ChangeNotifier {
  Tab tab = Tab.home;
  PermView permView = PermView.working;
  bool prDone = false;
  PermStatus? permFilter;
  String permSearch = '';
  PermSort permSort = PermSort.date;
  SponStatus? sponFilter;
  /// The chosen section of someone's own marathon calls. Nothing chosen shows who is still to call.
  CallResult? callFilter;
  DateTime? day;
  /// Chosen deliverables that have not been added yet, by sponsor.
  final Map<String, Map<String, int>> picks = {};
  Draft? draft;
  String language = 'en-IN';

  void set(VoidCallback f) {
    f();
    notifyListeners();
  }

  void go(Tab t) => set(() => tab = t);
  void openCalls([CallResult? r]) => set(() {
    tab = Tab.calls;
    callFilter = r;
  });
  void openPerms(PermStatus s) => set(() {
    tab = Tab.perms;
    permView = switch (s) { PermStatus.approved => PermView.approved, PermStatus.rejected => PermView.rejected, _ => PermView.working };
    permFilter = s.open ? s : null;
    permSearch = '';
  });

  void clear() => set(() {
    tab = Tab.home;
    permView = PermView.working;
    prDone = false;
    permFilter = null;
    permSearch = '';
    permSort = PermSort.date;
    sponFilter = null;
    callFilter = null;
    day = null;
    picks.clear();
    draft = null;
  });
}

final ui = Ui();

class UiScope extends InheritedNotifier<Ui> {
  const UiScope({super.key, required Ui ui, required super.child}) : super(notifier: ui);
}

extension UiContext on BuildContext {
  /// Rebuilds the widget when a tab, filter or choice changes.
  Ui get ui => dependOnInheritedWidgetOfExactType<UiScope>()!.notifier!;
}
