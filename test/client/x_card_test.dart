import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/x_card.dart';
import 'package:quax/post/attachment.dart';

void main() {
  test('Should keep the post readable when its card is malformed', () {
    final card = cardOfX({
      'name': 'unified_card',
      'binding_values': {
        'unified_card': {'string_value': '{not json'},
      },
    }, (link) => link);

    expect(card, isA<NativeAttachment>(), reason: 'The post says that the card cannot be shown, and the page still loads');
  });
}
