import '../../../core/models/chat_message.dart';

/// État d'un message que j'ai envoyé.
enum ReceiptState {
  /// ✓ enregistré sur le serveur.
  sent,

  /// ✓✓ gris : arrivé chez le destinataire (privé) ou chez au moins une
  /// personne (groupe).
  delivered,

  /// ✓✓ bleu : lu par le destinataire (privé) ou par au moins une personne
  /// (groupe) : il n'attend pas un collègue absent.
  read,
}

/// Personnes (autres que l'expéditeur) ayant lu ce message de groupe.
List<String> groupReaders(ChatMessage message) =>
    message.readBy.where((id) => id != message.senderId).toList();

/// Accusé d'un message, quel que soit son type (texte, photo, audio,
/// fichier).
ReceiptState receiptFor(ChatMessage message) {
  if (message.recipientId != null) {
    if (message.readAt != null) {
      return ReceiptState.read;
    }
    if (message.deliveredAt != null) {
      return ReceiptState.delivered;
    }
    return ReceiptState.sent;
  }
  if (groupReaders(message).isNotEmpty) {
    return ReceiptState.read;
  }
  if (message.deliveredTo.any((id) => id != message.senderId)) {
    return ReceiptState.delivered;
  }
  return ReceiptState.sent;
}

/// Lignes de messages après une relecture du serveur. [complete] : [fetched]
/// contient toute la conversation ; sinon, seulement les plus récents : les
/// plus anciens sont conservés, et un récent absent a été supprimé.
Map<String, Map<String, dynamic>> mergeChatRows(
  Map<String, Map<String, dynamic>> current,
  List<Map<String, dynamic>> fetched, {
  required bool complete,
}) {
  final byId = {for (final row in fetched) row['id'].toString(): row};
  if (complete || fetched.isEmpty) {
    return complete ? byId : current;
  }
  final oldest = fetched
      .map((row) => row['created_at'].toString())
      .reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
  return {
    for (final entry in current.entries)
      if (entry.value['created_at'].toString().compareTo(oldest) < 0)
        entry.key: entry.value,
    ...byId,
  };
}

/// Messages que je dois signaler comme reçus : venus d'un autre, visibles
/// par moi (groupe ou privé pour moi), pas encore signalés.
List<String> toMarkDelivered(List<ChatMessage> messages, String myId) => [
      for (final m in messages)
        if (m.id.isNotEmpty &&
            m.senderId != myId &&
            (m.recipientId == null || m.recipientId == myId) &&
            !m.deliveredTo.contains(myId) &&
            !m.readBy.contains(myId))
          m.id,
    ];

/// Messages affichés que je dois signaler comme lus.
List<String> toMarkRead(List<ChatMessage> messages, String myId) => [
      for (final m in messages)
        if (m.id.isNotEmpty &&
            m.senderId != myId &&
            (m.recipientId == null || m.recipientId == myId) &&
            !m.readBy.contains(myId) &&
            !(m.recipientId == myId && m.readAt != null))
          m.id,
    ];
