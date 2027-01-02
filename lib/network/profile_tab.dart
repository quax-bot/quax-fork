/// The tabs of a profile, in the order they are shown. The settings keep the names.
enum ProfileTab {
  posts,
  postsAndReplies,
  photos,

  /// The videos. Its name is the one the settings kept while the photos were in the same tab.
  media,

  /// The posts of the account the user saved, which come from no network.
  saved;

  /// Whether its replies show below the posts they answer.
  bool get hasThreads => this == posts || this == postsAndReplies;
}
