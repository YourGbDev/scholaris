// Single entry point for opening an applicant review from any workspace
// screen, so every list, queue and command result opens the same review.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../widgets/applicant_review_drawer.dart';

void openApplicantReview(
  BuildContext context,
  WidgetRef ref,
  Application app, {
  List<Application>? queue,
}) {
  final profiles = ref.read(providerApplicantProfilesProvider).valueOrNull ?? {};
  final scholarships = ref.read(providerScholarshipsProvider).valueOrNull ?? [];
  final scholarship = scholarships
      .where((s) => s.id == app.scholarshipId)
      .firstOrNull;
  ApplicantReviewDrawer.show(
    context,
    application: app,
    scholarship: scholarship,
    applicantProfile: profiles[app.userId],
    onStatusChanged: () =>
        ref.read(incomingApplicationsProvider.notifier).refresh(),
  );
}

/// Applications endorsed by an evaluator and waiting for the final decision.
bool wsAwaitingDecision(Application a) =>
    a.status == ApplicationStatus.underReview && a.endorsedBy != null;

/// Submitted applications waiting for an evaluator's endorsement.
bool wsAwaitingEndorsement(Application a) =>
    a.status == ApplicationStatus.submitted;
