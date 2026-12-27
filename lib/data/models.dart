typedef Json = Map<String, dynamic>;
DateTime _d(Object? v) => DateTime.parse('$v'.substring(0, 10));

enum Role {
  superAdmin('super', 'Super admin'), admin('admin', 'Admin'), sponsor('sponsor', 'Sponsorship team'), pr('pr', 'PR team'), member('member', 'Team member'), marathonAdmin('marathon_admin', 'Marathon admin'), marathon('marathon', 'Marathon team');
  const Role(this.key, this.label);
  final String key, label;
  static Role of(Object? k) => values.firstWhere((r) => r.key == k, orElse: () => member);

  // What each role may do. The database enforces the same rules.
  bool get isSuper => this == superAdmin;
  bool get isAdmin => this == superAdmin || this == admin;
  bool get sponsors => isAdmin || this == sponsor;
  /// Admins write anything, the sponsorship team MOUs and proposals only.
  bool get writes => sponsors;
  bool get perms => isAdmin || this == member;
  bool get finance => isAdmin || this == member;
  bool get prWork => isAdmin || this == sponsor || this == pr;
  /// Calls people for the marathon. [leads] uploads contacts and gives them out.
  bool get marathonOnly => this == marathonAdmin || this == marathon;
  bool get leads => isSuper || this == marathonAdmin;
  bool get prStatus => isAdmin || this == pr;
}

class Person {
  Person(Json j) : id = j['id'], name = j['name'], username = j['username'] ?? '', role = Role.of(j['role']), active = j['active'] ?? true;
  final String id, name, username;
  final Role role;
  final bool active;
}

class Event {
  Event(Json j) : id = j['id'], name = j['name'], year = j['year'], when = j['when_text'] ?? '', budget = j['budget'] ?? 0, archived = j['archived'] ?? false, balance = j['balance'] ?? 0;
  final String id, name, when;
  final int year;
  final num budget;
  final bool archived;
  num balance;
}

class Tx {
  Tx(Json j) : id = j['id'], eventId = j['event_id'], isIn = j['type'] == 'in', amount = j['amount'], note = j['note'], date = _d(j['date']), bill = j['bill_path'], created = '${j['created_at'] ?? ''}';
  final String id, eventId, note, created;
  final bool isIn;
  final num amount;
  final DateTime date;
  final String? bill;
}

enum PermStatus {
  toget('To get'), pending('In process'), approved('Approved'), rejected('Rejected');
  const PermStatus(this.label);
  final String label;
  bool get open => this == toget || this == pending;
}

class Permission {
  Permission(Json j) : id = j['id'], eventIds = List<String>.from(j['event_ids'] as List? ?? const []), title = j['title'], authority = j['authority'], status = PermStatus.values.byName(j['status']), due = _d(j['due']), ownerId = j['owner_id'], signed = j['signed_path'];
  final String id, title, authority;
  /// One permission can be for several events.
  final List<String> eventIds;
  final PermStatus status;
  final DateTime due;
  final String? ownerId, signed;
}

/// In the order the list is shown.
enum SponStatus {
  confirmed('Confirmed'), approached('Approached'), toapproach('To approach'), declined('Declined');
  const SponStatus(this.label);
  final String label;
}

class Sponsor {
  Sponsor(Json j) : id = j['id'], name = j['name'], status = SponStatus.values.byName(j['status']), contact = j['contact'] ?? '', email = j['email'] ?? '', phone = j['phone'] ?? '', year = j['year'], notes = j['notes'] ?? '';
  final String id, name, contact, email, phone, notes;
  final SponStatus status;
  final int year;
}

const prTypes = ['Reel', 'Post', 'Story', 'Shout-out', 'Banner', 'Other'];
enum PrStatus {
  todo('To do'), doing('Doing'), done('Posted');
  const PrStatus(this.label);
  final String label;
}

class PrItem {
  PrItem(Json j) : id = j['id'], sponsorId = j['sponsor_id'], name = j['name'], type = j['type'], details = j['details'] ?? '', ownerId = j['owner_id'], due = _d(j['due']), status = PrStatus.values.byName(j['status']), link = j['post_link'];
  final String id, sponsorId, name, type, details;
  final String? ownerId, link;
  final DateTime due;
  final PrStatus status;
}

const groups = ['Social media', 'Branding', 'On ground', 'Extras'];
class Deliverable {
  Deliverable(Json j) : id = j['id'], group = j['grp'], type = j['type'], name = j['name'], active = j['active'] ?? true;
  final String id, group, type, name;
  final bool active;
}

/// What was important in a meeting, one point on each line. Only the person who wrote it can see it.
class Meeting {
  Meeting(Json j) : id = j['id'], title = j['title'], date = _d(j['date']), points = '${j['points'] ?? ''}'.split('\n').map((x) => x.trim().replaceFirst(RegExp(r'^[-•*]\s+'), '')).where((x) => x.isNotEmpty).toList();
  final String id, title;
  final DateTime date;
  final List<String> points;
}

/// A task a person wrote for themselves. Only they can see it.
class Todo {
  Todo(Json j) : id = j['id'], title = j['title'], due = j['due'] == null ? null : _d(j['due']), done = j['done'] ?? false, meetingId = j['meeting_id'], created = '${j['created_at'] ?? ''}';
  final String id, title, created;
  final DateTime? due;
  final bool done;
  final String? meetingId;
}

/// What came of a call.
enum CallResult {
  probable('Probable'), registered('Registered'), rejected('Rejected');
  const CallResult(this.label);
  final String label;
}

/// Someone to call for the marathon.
class Runner {
  Runner(Json j) : id = j['id'], seq = j['seq'] ?? 0, name = j['name'], phone = j['phone'], result = CallResult.values.where((r) => r.name == j['result']).firstOrNull, assignedTo = j['assigned_to'], calledAt = j['called_at'];
  final String id, name, phone;
  final int seq;
  final CallResult? result;
  final String? assignedTo, calledAt;
}

class Signer {
  Signer(Json j) : id = j['id'], name = j['name'], title = j['title'], org = j['org'], active = j['active'] ?? true;
  final String id, name, title, org;
  final bool active;
}
