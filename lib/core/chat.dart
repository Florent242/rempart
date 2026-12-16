/// Message de chat éphémère échangé sur le canal Realtime d'une salle.
class ChatMessage {
  final String userId;
  final String name;
  final String text;
  final DateTime sentAt;

  const ChatMessage({
    required this.userId,
    required this.name,
    required this.text,
    required this.sentAt,
  });

  factory ChatMessage.fromPayload(Map<String, dynamic> payload) {
    final ts = payload['ts'];
    DateTime sentAt;
    if (ts is num) {
      sentAt = DateTime.fromMillisecondsSinceEpoch(ts.toInt());
    } else if (ts is String) {
      sentAt = DateTime.tryParse(ts) ?? DateTime.now();
    } else {
      sentAt = DateTime.now();
    }
    return ChatMessage(
      userId: payload['userId'] as String? ?? '',
      name: (payload['name'] as String?)?.trim().isNotEmpty == true
          ? payload['name'] as String
          : 'Joueur',
      text: (payload['text'] as String? ?? '').trim(),
      sentAt: sentAt,
    );
  }

  Map<String, dynamic> toPayload() => {
    'userId': userId,
    'name': name,
    'text': text,
    'ts': sentAt.millisecondsSinceEpoch,
  };
}
