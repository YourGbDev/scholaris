// lib/features/provider/intelligence/intelligence_service.dart
//
// Sends a provider's Intelligence request to the `ai-assist` Edge Function
// (supabase/functions/ai-assist), which calls the free Google Gemini API tier
// with a daily cap per account (migration 0050).
//
// Privacy: only the provider's sentence, their program titles and totals
// (counts per status and per program) are sent. Applicant names, grades,
// income, schools and documents never leave the app; organize commands are
// applied to the list on this device.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'applicant_view.dart';

/// Totals the AI may use to explain a workspace. No applicant records.
class IntelligenceStats {
  const IntelligenceStats({
    required this.total,
    required this.waiting,
    required this.decision,
    required this.approved,
    required this.notSelected,
    required this.programs,
  });

  final int total;
  final int waiting;
  final int decision;
  final int approved;
  final int notSelected;

  /// Program title, whether it is open, and how many applications it has.
  final List<({String title, bool open, int applications})> programs;

  Map<String, dynamic> toJson() => {
    'applications': {
      'total': total,
      'waiting_for_review': waiting,
      'awaiting_decision': decision,
      'approved_or_awarded': approved,
      'not_selected_or_withdrawn': notSelected,
    },
    'programs': [
      for (final p in programs.take(50))
        {'title': p.title, 'open': p.open, 'applications': p.applications},
    ],
  };
}

sealed class IntelligenceReply {
  const IntelligenceReply();
}

/// Plain answer (listing text, explanation of numbers, how-to).
class IntelligenceAnswer extends IntelligenceReply {
  const IntelligenceAnswer(this.text);
  final String text;
}

/// Organize the Applications list as described.
class IntelligenceOrganize extends IntelligenceReply {
  const IntelligenceOrganize(this.view, {this.note});
  final ApplicantView view;
  final String? note;
}

/// Why the AI could not answer, in words the provider can act on.
class IntelligenceUnavailable extends IntelligenceReply {
  const IntelligenceUnavailable(this.message);
  final String message;
}

abstract class IntelligenceService {
  Future<IntelligenceReply> ask({
    required String message,
    required bool organization,
    required IntelligenceStats stats,
    required List<IntelligenceProgram> programs,
  });
}

class SupabaseIntelligenceService implements IntelligenceService {
  const SupabaseIntelligenceService();

  static const notConnected =
      'Intelligence isn\'t connected yet, so it can only organize your '
      'applicants for now. Try "show my newest applicants".';

  @override
  Future<IntelligenceReply> ask({
    required String message,
    required bool organization,
    required IntelligenceStats stats,
    required List<IntelligenceProgram> programs,
  }) async {
    try {
      // The function tries two models for up to 15s each; past that, give up
      // with a clear message instead of "Thinking…" forever.
      final res = await Supabase.instance.client.functions
          .invoke(
            'ai-assist',
            body: {
              'mode': 'provider',
              'workspace': organization ? 'organization' : 'individual',
              'message': message,
              'context': stats.toJson(),
            },
          )
          .timeout(const Duration(seconds: 40));
      final data = res.data;
      if (data is! Map) {
        return const IntelligenceUnavailable(
          'Intelligence sent an answer it couldn\'t read. Try again.',
        );
      }
      final reply = (data['reply'] as String?)?.trim();
      if (data['type'] == 'organize') {
        return IntelligenceOrganize(
          ApplicantView.fromJson(Map<String, dynamic>.from(data), programs),
          note: reply,
        );
      }
      if (reply == null || reply.isEmpty) {
        return const IntelligenceUnavailable(
          'Intelligence didn\'t have an answer. Try asking another way.',
        );
      }
      return IntelligenceAnswer(reply);
    } on FunctionException catch (e) {
      final code = e.details is Map ? (e.details as Map)['error'] : null;
      if (e.status == 404 || code == 'not_configured') {
        return const IntelligenceUnavailable(notConnected);
      }
      if (code == 'provider_busy') {
        return const IntelligenceUnavailable(
          'Google\'s free AI is busy right now. Try again in a minute; '
          'organizing applicants still works.',
        );
      }
      if (e.status == 429 || code == 'daily_limit') {
        return const IntelligenceUnavailable(
          'You\'ve reached today\'s Intelligence limit. It resets tomorrow; '
          'organizing applicants still works.',
        );
      }
      if (e.status == 401 || e.status == 403) {
        return const IntelligenceUnavailable(
          'Sign in again to use Intelligence.',
        );
      }
      return const IntelligenceUnavailable(
        'Intelligence couldn\'t answer right now. Try again in a moment.',
      );
    } on TimeoutException {
      return const IntelligenceUnavailable(
        'Intelligence took too long to answer. Try again in a moment.',
      );
    } catch (_) {
      return const IntelligenceUnavailable(
        'Intelligence couldn\'t be reached. Check your connection and try '
        'again.',
      );
    }
  }
}

final intelligenceServiceProvider = Provider<IntelligenceService>(
  (ref) => const SupabaseIntelligenceService(),
);
