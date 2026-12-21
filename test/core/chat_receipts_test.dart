import 'package:flutter_test/flutter_test.dart';

import 'package:mdi_build/core/models/chat_message.dart';
import 'package:mdi_build/features/chat/domain/chat_receipts.dart';
import 'package:mdi_build/features/chat/presentation/providers/chat_providers.dart';

ChatMessage _m(
  String id, {
  String sender = 'me',
  String? to,
  String? project,
  String type = 'text',
  DateTime? deliveredAt,
  DateTime? readAt,
  List<String> deliveredTo = const [],
  List<String> readBy = const [],
  int minute = 0,
}) =>
    ChatMessage(
      id: id,
      companyId: 'c1',
      projectId: project,
      senderId: sender,
      senderName: sender,
      messageType: type,
      textContent: id,
      fileSize: 0,
      recipientId: to,
      createdAt: DateTime(2026, 10, 28, 9, minute),
      updatedAt: DateTime(2026, 10, 28, 9, minute),
      deliveredAt: deliveredAt,
      readAt: readAt,
      deliveredTo: deliveredTo,
      readBy: readBy,
    );

void main() {
  group('Accusés ✓ / ✓✓ / ✓✓ bleu', () {
    test('privé : envoyé, reçu, lu — quel que soit le type', () {
      for (final type in ['text', 'image', 'audio', 'file']) {
        expect(receiptFor(_m('a', to: 'u2', type: type)), ReceiptState.sent);
        expect(
            receiptFor(
                _m('a', to: 'u2', type: type, deliveredAt: DateTime(2026))),
            ReceiptState.delivered);
        expect(
            receiptFor(_m('a', to: 'u2', type: type, readAt: DateTime(2026))),
            ReceiptState.read);
      }
    });

    test('groupe : bleu dès qu’une personne a lu, sans attendre les absents',
        () {
      expect(receiptFor(_m('g', type: 'image')), ReceiptState.sent);
      expect(receiptFor(_m('g', type: 'audio', deliveredTo: ['u2'])),
          ReceiptState.delivered);
      final partial = _m('g', deliveredTo: ['u2'], readBy: ['u2']);
      expect(receiptFor(partial), ReceiptState.read);
      expect(groupReaders(partial), ['u2']);
      // L'expéditeur ne compte jamais comme lecteur.
      expect(receiptFor(_m('g', readBy: ['me'], deliveredTo: ['me'])),
          ReceiptState.sent);
    });

    test('messages à signaler reçus / lus', () {
      final list = [
        _m('mine'),
        _m('group', sender: 'u2'),
        _m('pour-moi', sender: 'u2', to: 'me'),
        _m('pour-autre', sender: 'u2', to: 'u3'),
        _m('deja-recu', sender: 'u2', deliveredTo: ['me']),
        _m('deja-lu', sender: 'u2', readBy: ['me']),
      ];
      expect(toMarkDelivered(list, 'me'), ['group', 'pour-moi']);
      expect(toMarkRead(list, 'me'), ['group', 'pour-moi', 'deja-recu']);
    });
  });

  group('Relecture de contrôle des messages', () {
    Map<String, dynamic> row(String id, String at, {List<String>? readBy}) =>
        {'id': id, 'created_at': at, 'read_by': readBy ?? const <String>[]};

    test('relecture complète : remplace tout', () {
      final merged = mergeChatRows(
        {'old': row('old', '2026-10-01')},
        [row('a', '2026-10-02')],
        complete: true,
      );
      expect(merged.keys, ['a']);
    });

    test(
        'derniers messages : garde les anciens, met à jour, retire les '
        'supprimés', () {
      final merged = mergeChatRows(
        {
          'old': row('old', '2026-10-01'),
          'gone': row('gone', '2026-10-03'),
          'kept': row('kept', '2026-10-04'),
        },
        [
          row('kept', '2026-10-04', readBy: ['u2']),
          row('win', '2026-10-02'),
        ],
        complete: false,
      );
      expect(merged.keys.toSet(), {'old', 'kept', 'win'});
      expect(merged['kept']!['read_by'], ['u2']);
    });

    test('relecture vide et partielle : ne vide pas l’écran', () {
      final current = {'old': row('old', '2026-10-01')};
      expect(mergeChatRows(current, const [], complete: false), current);
    });
  });

  test('format Postgres {a,b} des accusés', () {
    final map = {
      'id': 'x',
      'company_id': 'c',
      'sender_id': 's',
      'created_at': '2026-10-28T09:00:00Z',
      'updated_at': '2026-10-28T09:00:00Z',
      'read_by': '{u2,u3}',
      'delivered_to': '{}',
    };
    final message = ChatMessage.fromMap(map);
    expect(message.readBy, ['u2', 'u3']);
    expect(message.deliveredTo, isEmpty);
  });

  test('« Tous les projets » : regroupement par personne, sans perte', () {
    final all = [
      _m('1', sender: 'u2', project: 'pA', minute: 3),
      _m('2', sender: 'me', to: 'u2', minute: 1),
      _m('3', sender: 'u2', to: 'me', project: 'pB', minute: 2),
      _m('4', sender: 'u3', project: 'pA', minute: 4),
      _m('5', sender: 'u3', to: 'u2', minute: 5), // privé entre deux autres
    ];
    expect(messagesForPeer(all, myId: 'me', peerId: null).map((m) => m.id),
        ['2', '3', '1', '4']);
    expect(messagesForPeer(all, myId: 'me', peerId: 'u2').map((m) => m.id),
        ['2', '3', '1']);
    expect(
        messagesForPeer(all, myId: 'me', peerId: 'u3').map((m) => m.id), ['4']);
  });
}
