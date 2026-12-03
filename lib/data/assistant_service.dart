import 'package:supabase_flutter/supabase_flutter.dart';

class ChatMessage {
  const ChatMessage({required this.fromUser, required this.text});
  final bool fromUser;
  final String text;

  Map<String, String> toJson() =>
      {'role': fromUser ? 'user' : 'assistant', 'content': text};
}

enum AssistantError { offline, planRequired, rateLimited, failed }

class AssistantFailure implements Exception {
  const AssistantFailure(this.code);
  final AssistantError code;
}

/// عميل المساعد الذكي. الطلب يذهب إلى دالة الخادم arbahi-assistant
/// (مفتاح نموذج الذكاء الاصطناعي لا يوجد داخل التطبيق إطلاقاً).
class AssistantService {
  AssistantService(this._client);
  final SupabaseClient? _client;

  bool get available => _client != null;

  Future<String> ask({
    required String question,
    required Map<String, dynamic> context,
    required List<ChatMessage> history,
  }) async {
    final c = _client;
    if (c == null) throw const AssistantFailure(AssistantError.offline);
    try {
      final res = await c.functions.invoke(
        'arbahi-assistant',
        body: {
          'question': question,
          'context': context,
          'history': history.map((m) => m.toJson()).toList(),
        },
      );
      final data = res.data as Map<String, dynamic>;
      return (data['answer'] as String?)?.trim() ?? '';
    } on FunctionException catch (e) {
      switch (e.status) {
        case 403:
          throw const AssistantFailure(AssistantError.planRequired);
        case 429:
          throw const AssistantFailure(AssistantError.rateLimited);
        default:
          throw const AssistantFailure(AssistantError.failed);
      }
    } catch (_) {
      throw const AssistantFailure(AssistantError.offline);
    }
  }
}
