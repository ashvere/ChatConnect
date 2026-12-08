import '../models/chat_message.dart';
import '../models/chat_session.dart';

abstract class ChatRepository {
  Future<List<ChatSession>> getSessions();

  Future<List<ChatMessage>> getMessages(String sessionId);

  /// Sends [text] as a user message in [sessionId] and returns the reply —
  /// from Kai for an AI session, or a counselor for a counselor session.
  /// [alertRef] is the id the Kai backend reports a crisis under.
  Future<ChatMessage> sendMessage({
    required String sessionId,
    required String text,
    String? alertRef,
  });

  /// Erases the conversation with Kai.
  void clearKaiHistory() {}
}
