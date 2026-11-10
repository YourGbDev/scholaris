// lib/features/home/chat/student_chat_service.dart
//
// Student Chat (capstone AI feature, November 11, 2026). Sends a student's
// question to the "ai-assist" Edge Function in student mode, which answers
// with the free Google Gemini tier (or another configured AI service) and a
// daily cap per account (migration 0050).
//
// Privacy: the student's profile never leaves the app. The app already finds
// the student's matching scholarships on the device (matchesProvider); only
// those public listings, plus listings whose words match the question, are
// sent with the question and a short conversation history. The chat tells
// students not to type personal details.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../scholarships/models/scholarship.dart';
import '../../scholarships/services/grade_scale.dart';

/// Most listings sent with one question.
const kChatMaxListings = 12;

/// Words too common to tell scholarships apart.
const _stopWords = {
  'the', 'and', 'for', 'what', 'which', 'when', 'how', 'can', 'are', 'any',
  'scholarship', 'scholarships', 'grant', 'grants', 'program', 'apply',
  'with', 'that', 'this', 'there', 'about', 'need', 'does', 'have', 'from',
  'ano', 'ang', 'mga', 'para', 'sino', 'saan', 'paano', 'kailan', 'yung',
};

/// The public listings to send with [question]: the student's own matches
/// first (already ranked on the device), then open listings whose title,
/// provider or description shares words with the question, then the soonest
/// deadlines. Closed and past-deadline listings are left out.
List<Scholarship> chatListingsFor(
  String question, {
  required List<Scholarship> matches,
  required List<Scholarship> all,
  DateTime? today,
}) {
  final now = today ?? DateTime.now();
  bool open(Scholarship s) =>
      s.isActive && !s.deadline.isBefore(DateTime(now.year, now.month, now.day));

  final words = question
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((w) => w.length >= 3 && !_stopWords.contains(w))
      .toSet();
  int relevance(Scholarship s) {
    final text = '${s.title} ${s.provider ?? ''} ${s.description ?? ''} '
            '${s.coverage} ${(s.requiredCourses ?? const []).join(' ')}'
        .toLowerCase();
    return words.where(text.contains).length;
  }

  final picked = <String, Scholarship>{};
  for (final s in matches.where(open).take(8)) {
    picked[s.id] = s;
  }
  final rest = all.where((s) => open(s) && !picked.containsKey(s.id)).toList()
    ..sort((a, b) {
      final r = relevance(b).compareTo(relevance(a));
      return r != 0 ? r : a.deadline.compareTo(b.deadline);
    });
  for (final s in rest) {
    if (picked.length >= kChatMaxListings) break;
    picked[s.id] = s;
  }
  return picked.values.toList();
}

/// A listing as the AI sees it: public fields only.
Map<String, dynamic> chatListingJson(Scholarship s, {required bool match}) => {
  'id': s.id,
  'title': s.title,
  'provider': s.provider ?? '',
  'description': s.description ?? '',
  'deadline': s.deadline.toIso8601String().substring(0, 10),
  'amount_php': s.amount.round(),
  'coverage': s.coverage,
  'frequency': s.frequency,
  'grade_requirement': s.minGpa > 0 ? gradeCutoffLabel(s.minGpa) : '',
  'year_levels': s.requiredYearLevels ?? const <int>[],
  'courses': s.requiredCourses ?? const <String>[],
  'location': s.locationRestriction ?? '',
  'monthly_income_limit_php': s.maxMonthlyIncome?.round() ?? 0,
  'for_pwd': s.forPwd ?? false,
  'for_indigenous': s.forIndigenous ?? false,
  'slots': s.slots ?? 0,
  'matches_profile': match,
};

class ChatTurn {
  const ChatTurn.student(this.text) : fromStudent = true, listingIds = const [];
  const ChatTurn.companion(this.text, {this.listingIds = const []})
    : fromStudent = false;

  final bool fromStudent;
  final String text;

  /// Listings the answer is about, shown as "Open" buttons.
  final List<String> listingIds;
}

sealed class ChatReply {
  const ChatReply();
}

class ChatAnswer extends ChatReply {
  const ChatAnswer(this.text, {this.listingIds = const []});
  final String text;
  final List<String> listingIds;
}

class ChatUnavailable extends ChatReply {
  const ChatUnavailable(this.message);
  final String message;
}

abstract class StudentChatService {
  Future<ChatReply> ask({
    required String question,
    required String companion,
    required List<ChatTurn> history,
    required List<Map<String, dynamic>> listings,
  });
}

class SupabaseStudentChatService implements StudentChatService {
  const SupabaseStudentChatService();

  static const notConnected =
      'Chat isn\'t connected yet. In the meantime, Discover shows every open '
      'scholarship and what it asks for.';

  @override
  Future<ChatReply> ask({
    required String question,
    required String companion,
    required List<ChatTurn> history,
    required List<Map<String, dynamic>> listings,
  }) async {
    try {
      final res = await Supabase.instance.client.functions
          .invoke(
            'ai-assist',
            body: {
              'mode': 'student',
              'companion': companion,
              'message': question,
              'history': [
                for (final t in history.reversed.take(6).toList().reversed)
                  {
                    'role': t.fromStudent ? 'user' : 'assistant',
                    'text': t.text,
                  },
              ],
              'context': {'listings': listings},
            },
          )
          .timeout(const Duration(seconds: 45));
      final data = res.data;
      if (data is! Map) {
        return const ChatUnavailable(
          'I couldn\'t read that answer. Please try again.',
        );
      }
      final reply = (data['reply'] as String?)?.trim() ?? '';
      if (reply.isEmpty) {
        return const ChatUnavailable(
          'I don\'t have an answer for that yet. Try asking another way.',
        );
      }
      final ids = (data['listing_ids'] as List?)?.whereType<String>().toList();
      return ChatAnswer(reply, listingIds: ids ?? const []);
    } on FunctionException catch (e) {
      final code = e.details is Map ? (e.details as Map)['error'] : null;
      if (e.status == 404 || code == 'not_configured') {
        return const ChatUnavailable(notConnected);
      }
      if (code == 'provider_busy') {
        return const ChatUnavailable(
          'Lots of people are asking right now. Please try again in a minute.',
        );
      }
      if (e.status == 429 || code == 'daily_limit') {
        return const ChatUnavailable(
          'You\'ve reached today\'s chat limit. It resets tomorrow; Discover '
          'and your Tracker still work.',
        );
      }
      if (e.status == 401 || e.status == 403) {
        return const ChatUnavailable('Please sign in again to use Chat.');
      }
      return const ChatUnavailable(
        'I couldn\'t answer right now. Please try again in a moment.',
      );
    } on TimeoutException {
      return const ChatUnavailable(
        'That took too long. Please try again in a moment.',
      );
    } catch (_) {
      return const ChatUnavailable(
        'I couldn\'t connect. Check your internet and try again.',
      );
    }
  }
}

final studentChatServiceProvider = Provider<StudentChatService>(
  (ref) => const SupabaseStudentChatService(),
);

/// The conversation for this visit, kept while the app is open.
class StudentChatConversation extends Notifier<List<ChatTurn>> {
  @override
  List<ChatTurn> build() => const [];

  void add(ChatTurn t) => state = [...state, t];
  void clear() => state = const [];
}

final studentChatConversationProvider =
    NotifierProvider<StudentChatConversation, List<ChatTurn>>(
      StudentChatConversation.new,
    );
