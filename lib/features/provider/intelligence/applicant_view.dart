// lib/features/provider/intelligence/applicant_view.dart
//
// How the provider Intelligence tab organizes the applicant list. A request
// like "show my newest applicants" becomes an [ApplicantView] (status filter,
// order, optional program), which the Applications tab applies on this
// device. Applicant data never goes to the AI: the request is read here by
// [parseApplicantCommand], or by the AI from the sentence plus program titles
// only (see IntelligenceService).

/// Which applications to show. Organization workspaces split waiting into
/// awaiting endorsement ([waiting]) and awaiting decision ([decision]);
/// individual workspaces treat both as waiting.
enum ApplicantStatusView { all, waiting, decision, approved, notSelected }

enum ApplicantOrder { newest, oldest, nameAZ, nameZA }

/// A provider's program, as far as Intelligence needs it: no applicant data.
typedef IntelligenceProgram = ({String id, String title});

class ApplicantView {
  const ApplicantView({
    this.status = ApplicantStatusView.all,
    this.order = ApplicantOrder.newest,
    this.scholarshipId,
    this.programTitle,
  });

  final ApplicantStatusView status;
  final ApplicantOrder order;
  final String? scholarshipId;
  final String? programTitle;

  bool get byName =>
      order == ApplicantOrder.nameAZ || order == ApplicantOrder.nameZA;

  /// Ascending as the Applications tab means it (A to Z, or oldest first).
  bool get ascending =>
      order == ApplicantOrder.nameAZ || order == ApplicantOrder.oldest;

  /// One sentence for the conversation, e.g. "Showing approved applicants for
  /// Bagwis Science Scholarship, newest first."
  String describe() {
    final who = switch (status) {
      ApplicantStatusView.all => 'all applicants',
      ApplicantStatusView.waiting => 'applicants waiting for review',
      ApplicantStatusView.decision => 'applicants awaiting a decision',
      ApplicantStatusView.approved => 'approved applicants',
      ApplicantStatusView.notSelected => 'applicants not selected',
    };
    final order = switch (this.order) {
      ApplicantOrder.newest => 'newest first',
      ApplicantOrder.oldest => 'oldest first',
      ApplicantOrder.nameAZ => 'by name, A to Z',
      ApplicantOrder.nameZA => 'by name, Z to A',
    };
    final program = programTitle == null ? '' : ' for $programTitle';
    return 'Showing $who$program, $order.';
  }

  /// Reads the AI's organize command. Unknown values fall back to the
  /// defaults; a program is kept only if it names one of [programs] exactly.
  static ApplicantView fromJson(
    Map<String, dynamic> json,
    List<IntelligenceProgram> programs,
  ) {
    final status = switch (json['status']) {
      'waiting' => ApplicantStatusView.waiting,
      'decision' => ApplicantStatusView.decision,
      'approved' => ApplicantStatusView.approved,
      'not_selected' => ApplicantStatusView.notSelected,
      _ => ApplicantStatusView.all,
    };
    final order = switch (json['order']) {
      'oldest' => ApplicantOrder.oldest,
      'name_az' => ApplicantOrder.nameAZ,
      'name_za' => ApplicantOrder.nameZA,
      _ => ApplicantOrder.newest,
    };
    final title = (json['program'] as String?)?.trim().toLowerCase();
    IntelligenceProgram? program;
    if (title != null && title.isNotEmpty) {
      for (final p in programs) {
        if (p.title.trim().toLowerCase() == title) program = p;
      }
    }
    return ApplicantView(
      status: status,
      order: order,
      scholarshipId: program?.id,
      programTitle: program?.title,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ApplicantView &&
      other.status == status &&
      other.order == order &&
      other.scholarshipId == scholarshipId;

  @override
  int get hashCode => Object.hash(status, order, scholarshipId);

  @override
  String toString() => '${status.name}-${order.name}-${scholarshipId ?? 'all'}';
}

bool _has(String text, List<String> words) => words.any(text.contains);

/// Words too common in program titles to identify one.
const _genericWords = {
  'scholarship',
  'scholarships',
  'grant',
  'grants',
  'program',
  'programs',
  'award',
  'awards',
  'fund',
  'student',
  'students',
  'college',
  'senior',
  'high',
  'school',
  'undergraduate',
  'with',
  'from',
  'applicants',
  'applicant',
};

/// Reads common organize requests on this device ("show my newest
/// applicants", "only approved ones for Bagwis", "sort applicants A to Z")
/// so they work without the AI and use none of the daily AI quota. Returns
/// null when [text] isn't a request to organize applicants.
ApplicantView? parseApplicantCommand(
  String text,
  List<IntelligenceProgram> programs,
) {
  final t = ' ${text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')} '
      .replaceAll(RegExp(r'\s+'), ' ');
  final aboutApplicants = _has(t, [' applicant', ' application', ' applied']);
  final organizeVerb = _has(t, [
    ' organize',
    ' organise',
    ' sort',
    ' arrange',
    ' order',
    ' show',
    ' list',
    ' filter',
    ' only ',
    ' see ',
  ]);
  if (!aboutApplicants || !organizeVerb) return null;
  // Questions about the numbers ("how many…", "why…") are for the AI.
  if (_has(t, [' how many', ' why ', ' explain', ' write', ' draft'])) {
    return null;
  }

  var order = ApplicantOrder.newest;
  if (_has(t, [' z to a', ' z a ', ' reverse alphabetical'])) {
    order = ApplicantOrder.nameZA;
  } else if (_has(t, [' a to z', ' a z ', ' alphabetical', ' by name', ' name'])) {
    order = ApplicantOrder.nameAZ;
  } else if (_has(t, [' oldest', ' earliest', ' first applied', ' first come'])) {
    order = ApplicantOrder.oldest;
  }

  var status = ApplicantStatusView.all;
  if (_has(t, [' not selected', ' declined', ' rejected', ' withdrawn'])) {
    status = ApplicantStatusView.notSelected;
  } else if (_has(t, [' approved', ' awarded', ' accepted'])) {
    status = ApplicantStatusView.approved;
  } else if (_has(t, [' awaiting decision', ' for decision', ' endorsed', ' to decide'])) {
    status = ApplicantStatusView.decision;
  } else if (_has(t, [
    ' pending',
    ' waiting',
    ' to review',
    ' for review',
    ' need review',
    ' needs review',
    ' unreviewed',
    ' new applicants',
  ])) {
    status = ApplicantStatusView.waiting;
  }

  // A program matches by its distinctive words ("Bagwis" for "Bagwis Science
  // Scholarship"). The best-matching program wins; a tie means the request
  // didn't say which one, so no program filter is applied.
  IntelligenceProgram? program;
  var best = 0;
  var tie = false;
  for (final p in programs) {
    final words = p.title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
        .split(' ')
        .where((w) => w.length >= 4 && !_genericWords.contains(w));
    final score = words.where((w) => t.contains(' $w ')).length;
    if (score > best) {
      best = score;
      program = p;
      tie = false;
    } else if (score == best && score > 0) {
      tie = true;
    }
  }
  if (tie) program = null;

  return ApplicantView(
    status: status,
    order: order,
    scholarshipId: program?.id,
    programTitle: program?.title,
  );
}
