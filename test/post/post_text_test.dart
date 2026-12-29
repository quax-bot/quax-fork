import 'package:flutter_test/flutter_test.dart';
import 'package:quax/post/post_text.dart';

PostText _text({String url = 'https://quax.dev'}) => PostText([
  const PlainPart('Hi ', emphasis: {TextEmphasis.bold}),
  const MentionPart('jack', id: '12'),
  LinkPart('quax.dev', url),
]);

void main() {
  test('Should equal a text that reads and opens the same', () {
    expect(_text(), _text(), reason: 'A text built again should not lose what the user selected');
    expect(_text().hashCode, _text().hashCode, reason: 'Equal texts have the same hash');
  });

  test('Should differ from a text whose link leads elsewhere', () {
    expect(_text(), isNot(_text(url: 'https://example.org')), reason: 'The link to open changed, though it reads the same');
  });

  test('Should be the same once stored and read back', () {
    expect(PostText.fromJson(_text().toJson()), _text(), reason: 'A saved post keeps its links and its emphasis');
  });
}
