// Single entry point for opening an applicant review from any workspace
// screen, so every list, queue and command result opens the same review.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../applications/models/application.dart';
import 'ws_review_page.dart';

void openApplicantReview(
  BuildContext context,
  WidgetRef ref,
  Application app, {
  List<Application>? queue,
}) {
  WsReviewPage.open(context, app: app, queue: queue);
}

/// Applications endorsed by an evaluator and waiting for the final decision.
bool wsAwaitingDecision(Application a) =>
    a.status == ApplicationStatus.underReview && a.endorsedBy != null;

/// Submitted applications waiting for an evaluator's endorsement.
bool wsAwaitingEndorsement(Application a) =>
    a.status == ApplicationStatus.submitted;
