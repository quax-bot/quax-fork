import 'package:quax/client/x_post.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/utils/json.dart';

/// Tells the posts stored in the model of QuaX from the older ones, which hold no version and have the shape of X.
const _version = 2;

Json storedPost(Post post) => {'v': _version, ...post.toJson()};

Post readStoredPost(Json json) => json['v'] == null ? savedPostOfX(json) : Post.fromJson(json);

Json storedConversation(Conversation conversation) => {
  'id': conversation.id,
  'posts': conversation.posts.map(storedPost).toList(),
  if (conversation.isPinned) 'pinned': true,
};

/// Reads a conversation, stored under other names when QuaX only knew X.
Conversation readStoredConversation(Json json) => Conversation(
  id: '${json['id']}',
  posts: jsonObjects(json['posts'] ?? json['tweets']).map(readStoredPost).toList(),
  isPinned: (json['pinned'] ?? json['isPinned']) == true,
);
