// Status vocabulary for the Applications screen, expressed with the kit badge.

import 'package:flutter/material.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';

/// Canonical status key: lower-case, with "underreview" folded in.
String applicationStatusKey(String status) {
  final st = status.toLowerCase().trim();
  return st == 'underreview' ? 'under_review' : st;
}

String applicationStatusLabel(String status) {
  switch (applicationStatusKey(status)) {
    case 'approved':
      return 'Approved';
    case 'awarded':
      return 'Awarded';
    case 'submitted':
      return 'Submitted';
    case 'under_review':
      return 'Under review';
    case 'shortlisted':
      return 'Shortlisted';
    case 'rejected':
      return 'Rejected';
    case 'withdrawn':
      return 'Withdrawn';
    case 'draft':
    case '':
      return 'Draft';
    default:
      final st = status.trim();
      return st[0].toUpperCase() + st.substring(1);
  }
}

WsTone applicationStatusTone(String status) {
  switch (applicationStatusKey(status)) {
    case 'approved':
    case 'awarded':
      return WsTone.success;
    case 'submitted':
      return WsTone.info;
    case 'under_review':
      return WsTone.warning;
    case 'rejected':
      return WsTone.danger;
    case 'shortlisted':
      return WsTone.neutral;
    default:
      return WsTone.muted;
  }
}

/// Status pill (color supplements the text label).
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) => Align(
    widthFactor: 1,
    heightFactor: 1,
    alignment: Alignment.centerLeft,
    child: WsBadge(
      applicationStatusLabel(status),
      tone: applicationStatusTone(status),
    ),
  );
}
