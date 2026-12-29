import 'dart:async';
import 'dart:convert';

import 'package:dart_twitter_api/twitter_api.dart';
import 'package:ffcache/ffcache.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client_regular_account.dart';
import 'package:quax/client/regulated_fetch.dart';
import 'package:quax/client/x_profile.dart';
import 'package:quax/client/x_timeline.dart';
import 'package:quax/community/community.dart';
import 'package:quax/lists/x_list.dart';
import 'package:quax/network/profile_tab.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/space/space.dart';
import 'package:quax/utils/cache.dart';
import 'package:quax/utils/json.dart';
import 'package:quax/utils/paging.dart';

/// Sends a request to X.
typedef XFetch = Future<http.Response> Function(Uri uri);

class _QuackerTwitterClient extends TwitterClient {
  _QuackerTwitterClient() : super(consumerKey: '', consumerSecret: '', token: '', secret: '');

  @override
  Future<http.Response> get(Uri uri, {Map<String, String>? headers, Duration? timeout}) =>
      RegulatedFetch.instance.get(uri, headers: headers, timeout: timeout).then(checkStatusCode);

  static Future<http.Response> _withCheckedResponseStatusCode(Future<http.Response> request, {Duration? timeout}) =>
      request.timeout(timeout ?? requestTimeout).then(checkStatusCode);
}

/// The answer of X when it is a success, or the error it stands for.
Future<http.Response> checkStatusCode(http.Response response) {
  if (response.statusCode >= 200 && response.statusCode < 300) {
    return Future.value(response);
  } else if (response.statusCode == 404) {
    return Future.error(NotFoundException());
  } else {
    return Future.error(HttpException(response));
  }
}

const searchTimelinePath = '/i/api/graphql/sWZ1gDRWJeyq091NSuyu8A/SearchTimeline';

const communityTweetsPath = '/i/api/graphql/vg996pAgb55qJhjvxOu18g/CommunityTweetsTimeline';

/// The requests to X. What they answer is read apart, so that a recorded answer can be read by the same code.
class Twitter {
  static TwitterApi _twitterApi = TwitterApi(client: _QuackerTwitterClient());

  @visibleForTesting
  static set client(AbstractTwitterClient client) => _twitterApi = TwitterApi(client: client);

  static final FFCache _cache = FFCache();

  static Future<Json> _get(Uri uri, {XFetch? send}) async =>
      jsonDecode((await (send ?? _twitterApi.client.get)(uri)).body) as Json;

  static const Map<String, bool> _timelineFeatures = {
    "articles_preview_enabled": true,
    "c9s_tweet_anatomy_moderator_badge_enabled": true,
    "communities_web_enable_tweet_community_results_fetch": true,
    "content_disclosure_ai_generated_indicator_enabled": true,
    "content_disclosure_indicator_enabled": true,
    "creator_subscriptions_tweet_preview_api_enabled": true,
    "freedom_of_speech_not_reach_fetch_enabled": true,
    "graphql_is_translatable_rweb_tweet_is_translatable_enabled": true,
    "longform_notetweets_consumption_enabled": true,
    "longform_notetweets_inline_media_enabled": false,
    "longform_notetweets_rich_text_read_enabled": true,
    "post_ctas_fetch_enabled": true,
    "premium_content_api_read_enabled": false,
    "profile_label_improvements_pcf_label_in_post_enabled": true,
    "responsive_web_edit_tweet_api_enabled": true,
    "responsive_web_enhance_cards_enabled": false,
    "responsive_web_graphql_timeline_navigation_enabled": true,
    "responsive_web_grok_analysis_button_from_backend": true,
    "responsive_web_grok_analyze_button_fetch_trends_enabled": false,
    "responsive_web_grok_analyze_post_followups_enabled": true,
    "responsive_web_grok_annotations_enabled": true,
    "responsive_web_grok_community_note_auto_translation_is_enabled": true,
    "responsive_web_grok_image_annotation_enabled": true,
    "responsive_web_grok_imagine_annotation_enabled": true,
    "responsive_web_grok_share_attachment_enabled": true,
    "responsive_web_grok_show_grok_translated_post": true,
    "responsive_web_jetfuel_frame": true,
    "responsive_web_jetfuel_supplementary_frame_enabled": false,
    "responsive_web_made_on_x_label_enabled": false,
    "responsive_web_nested_quote_preview_enabled": true,
    "responsive_web_profile_redirect_enabled": true,
    "responsive_web_twitter_article_tweet_consumption_enabled": true,
    "rweb_cashtags_composer_attachment_enabled": true,
    "rweb_cashtags_enabled": true,
    "rweb_conversational_replies_downvote_enabled": false,
    "rweb_tipjar_consumption_enabled": false,
    "rweb_sports_post_context_enabled": false,
    "rweb_video_screen_enabled": false,
    "standardized_nudges_misinfo": true,
    "tweet_with_visibility_results_prefer_gql_limited_actions_policy_enabled": true,
    "verified_phone_label_enabled": false,
    "view_counts_everywhere_api_enabled": true,
    "x_elections_post_context_enabled": true,
  };

  static final _postsByIdsFeatures = Map.of(_timelineFeatures)
    ..remove("responsive_web_enhance_cards_enabled")
    ..remove("responsive_web_jetfuel_supplementary_frame_enabled")
    ..remove("rweb_video_screen_enabled");

  static const Map<String, bool> _profileFeatures = {
    "creator_subscriptions_tweet_preview_api_enabled": true,
    "hidden_profile_subscriptions_enabled": true,
    "highlights_tweets_tab_ui_enabled": true,
    "profile_label_improvements_pcf_label_in_post_enabled": true,
    "responsive_web_graphql_timeline_navigation_enabled": true,
    "responsive_web_profile_redirect_enabled": true,
    "responsive_web_twitter_article_notes_tab_enabled": true,
    "rweb_tipjar_consumption_enabled": false,
    "subscriptions_feature_can_gift_premium": false,
    "subscriptions_verification_info_is_identity_verified_enabled": true,
    "subscriptions_verification_info_verified_since_enabled": true,
    "verified_phone_label_enabled": false,
  };

  static Future<Profile> getProfileById(String id) => _getProfile(_userByRestIdUri(id));

  /// Asks with the auth header of an account not saved yet, while it logs in: the other requests only use saved
  /// accounts.
  static Future<Profile> getProfileByIdWithAuthHeader(String id, Map<String, String> authHeader) => _getProfile(
    _userByRestIdUri(id),
    send: (uri) => _QuackerTwitterClient._withCheckedResponseStatusCode(
      XRegularAccount().fetch(uri, log: XRegularAccount.log, authHeader: authHeader),
    ),
  );

  static Uri _userByRestIdUri(String id) =>
      Uri.https('twitter.com', '/i/api/graphql/Qs44y3K0SXxItjNi6mUFQA/UserByRestId', {
        'variables': jsonEncode({
          'userId': id,
          'withHighlightedLabel': true,
          'withSafetyModeUserFields': true,
          'withSuperFollowsUserFields': true,
        }),
        'features': jsonEncode(_profileFeatures),
      });

  static Future<Profile> getProfileByScreenName(String screenName) async {
    if (screenName.startsWith('@')) {
      screenName = screenName.substring(1);
    }
    var uri = Uri.https('x.com', '/i/api/graphql/AMIBMjtxEEATh4z8V9GtRg/UserByScreenName', {
      'variables': jsonEncode({'screen_name': screenName.toLowerCase(), "withGrokTranslatedBio": true}),
      'features': jsonEncode(_profileFeatures),
      'fieldToggles': jsonEncode({"withPayments": false, "withAuxiliaryUserLabels": true}),
    });

    return _getProfile(uri);
  }

  static Future<Profile> _getProfile(Uri uri, {XFetch? send}) async =>
      parseProfile(await _get(uri, send: send), uri.toString());

  static Future<CursorPage<String, Author>> getFollowing(String userId, {String? cursor, int count = 200}) =>
      _getFollows('28TzLNUpOoduwH1w8n3vlw/Following', userId, count, cursor);

  static Future<CursorPage<String, Author>> getFollowers(String userId, {String? cursor, int count = 200}) =>
      _getFollows('RE3xM4v1QcKYtlhEEcEuig/Followers', userId, count, cursor);

  static Future<CursorPage<String, Author>> _getFollows(String path, String userId, int count, String? cursor) async {
    final uri = Uri.https('x.com', '/i/api/graphql/$path', {
      "variables": jsonEncode({
        "userId": userId,
        "count": count,
        "cursor": ?cursor,
        "includePromotedContent": false,
        "withGrokTranslatedBio": true,
      }),
      "features": jsonEncode(_timelineFeatures),
    });
    return parseFollows(await _get(uri));
  }

  static Future<PostPage> getPost(String id, {String? cursor}) async {
    Map<String, dynamic> defaultParam = {
      "variables": jsonEncode({
        "focalTweetId": "0",
        "with_rux_injections": false,
        "rankingMode": "Relevance",
        "includePromotedContent": true,
        "withCommunity": true,
        "withQuickPromoteEligibilityTweetFields": true,
        "withBirdwatchNotes": true,
        "withVoice": true,
      }),
      "features": jsonEncode(_timelineFeatures),
      "fieldToggles": jsonEncode({
        "withPayments": false,
        "withDmBlocks": false,
        "withArticleRichContentState": true,
        "withArticlePlainText": false,
        "withArticleSummaryText": true,
        "withArticleVoiceOver": true,
        "withGrokAnalyze": false,
        "withDisallowedReplyControls": false,
      }),
    };

    Map<String, dynamic> variables = json.decode(defaultParam["variables"].toString());
    variables["focalTweetId"] = id;

    if (cursor != null) {
      variables['cursor'] = cursor;
      variables['referrer'] = 'tweet';
    }

    defaultParam["variables"] = json.encode(variables);

    return parsePostDetail(
      await _get(Uri.https('x.com', '/i/api/graphql/lAupyVZsL-_LtGuRfwzAaQ/TweetDetail', defaultParam)),
    );
  }

  /// The posts among [ids] that X still shows, by id.
  static Future<Map<String, Post>> getPostsByIds(List<String> ids) async {
    final body = await _get(
      Uri.https('x.com', '/i/api/graphql/yW_CmYWEKwaOpAEHpNSReg/TweetResultsByRestIds', {
        'variables': jsonEncode({
          "tweetIds": ids,
          "includePromotedContent": true,
          "withBirdwatchNotes": true,
          "withVoice": true,
          "withCommunity": true,
        }),
        'features': jsonEncode(_postsByIdsFeatures),
        'fieldToggles': jsonEncode({
          "withArticleRichContentState": true,
          "withArticlePlainText": false,
          "withArticleSummaryText": true,
          "withArticleVoiceOver": true,
          "withPayments": false,
        }),
      }),
    );
    return {for (final post in parsePostsByIds(body)) post.id: post};
  }

  /// What the website sends for a typed search, tab by tab.
  static Uri _searchUri(String query, String product, int count, String? cursor) {
    return Uri.https('x.com', searchTimelinePath, {
      'variables': jsonEncode({
        "rawQuery": query,
        "count": count,
        "cursor": ?cursor,
        "querySource": "typed_query",
        "product": product,
        "withGrokTranslatedBio": product == "People" || product == "Top",
        "withQuickPromoteEligibilityTweetFields": false,
      }),
      'features': jsonEncode(_timelineFeatures),
    });
  }

  static Future<PostPage> searchPosts(String query, {String? cursor, String product = "Latest", XFetch? send}) async =>
      parsePostSearch(await _get(_searchUri(query, product, 20, cursor), send: send), isMedia: product == "Media");

  static const Map<String, bool> _communityFeatures = {
    "c9s_list_members_action_api_enabled": false,
    "c9s_superc9s_indication_enabled": false,
  };

  static Future<Community> getCommunity(String id) async {
    final uri = Uri.https('x.com', '/i/api/graphql/-ElI1vg3dYbttVMhBhGdLw/CommunityQuery', {
      'variables': jsonEncode({'communityId': id}),
      'features': jsonEncode(_communityFeatures),
    });
    return Community.fromGraphql(await _get(uri)) ?? (throw NotFoundException());
  }

  static Future<PostPage> getCommunityPosts(
    String id, {
    String? cursor,
    CommunityRanking ranking = CommunityRanking.top,
    XFetch? send,
  }) async {
    final uri = Uri.https('x.com', communityTweetsPath, {
      'variables': jsonEncode({
        'communityId': id,
        'count': 20,
        'cursor': ?cursor,
        'displayLocation': 'Community',
        'rankingMode': ranking.rankingMode,
        'withCommunity': true,
      }),
      'features': jsonEncode(_timelineFeatures),
    });
    return parseCommunityPosts(await _get(uri, send: send));
  }

  static Future<CursorPage<String, Author>> getCommunityMembers(String id, {String? cursor}) async {
    final uri = Uri.https('x.com', '/i/api/graphql/woAp_YdzAdqnWDrqLTNpAw/membersSliceTimeline_Query', {
      'variables': jsonEncode({'communityId': id, 'cursor': cursor}),
    });
    return parseCommunityMembers(await _get(uri));
  }

  static Future<CursorPage<String, Community>> searchCommunities(String query, {String? cursor}) async {
    final uri = Uri.https('x.com', '/i/api/graphql/HKgnJbw10TZW41Na4ToaSw/CommunitiesSearchQuery', {
      'variables': jsonEncode({'query': query, 'cursor': cursor}),
    });
    return parseCommunitySearch(await _get(uri));
  }

  static const Map<String, bool> _listFeatures = {
    "profile_label_improvements_pcf_label_in_post_enabled": true,
    "responsive_web_graphql_timeline_navigation_enabled": true,
    "responsive_web_profile_redirect_enabled": true,
    "rweb_tipjar_consumption_enabled": false,
    "verified_phone_label_enabled": false,
  };

  static Future<XList> getList(String id) async {
    final uri = Uri.https('x.com', '/i/api/graphql/T-YE5ZY0cd0UVtWu8AP04Q/ListByRestId', {
      'variables': jsonEncode({'listId': id}),
      'features': jsonEncode(_listFeatures),
    });
    return XList.fromGraphql(await _get(uri)) ?? (throw NotFoundException());
  }

  /// The latest posts of the members of a list.
  static Future<PostPage> getListPosts(String id, {String? cursor}) async =>
      parseListPosts(await _get(_listTimelineUri('7yT614JXCjkdG42WhigQ6A/ListLatestTweetsTimeline', id, cursor)));

  static Future<CursorPage<String, Author>> getListMembers(String id, {String? cursor}) async =>
      parseListMembers(await _get(_listTimelineUri('OIEG37iplCmNuZ89h_jMeg/ListMembers', id, cursor)));

  static Future<CursorPage<String, Author>> getListFollowers(String id, {String? cursor}) async =>
      parseListFollowers(await _get(_listTimelineUri('4wrnwj9NviCAd7ucMjSFBw/ListSubscribers', id, cursor)));

  static Uri _listTimelineUri(String path, String id, String? cursor) =>
      Uri.https('x.com', '/i/api/graphql/$path', {
        'variables': jsonEncode({'listId': id, 'count': 20, 'cursor': ?cursor}),
        'features': jsonEncode(_timelineFeatures),
      });

  static Future<CursorPage<String, XList>> searchLists(String query, {String? cursor}) async =>
      parseListSearch(await _get(_searchUri(query, 'Lists', 20, cursor)));

  static Future<List<Author>> searchUsers(String query) async =>
      parseUserSearch(await _get(_searchUri(query, 'People', 20, null))).items;

  static Future<List<TrendLocation>> getTrendLocations() async {
    var result = await _cache.getOrCreateAsJSON('trends.locations', const Duration(days: 2), () async {
      var locations = await _twitterApi.trendsService.available();

      return jsonEncode(locations.map((e) => e.toJson()).toList());
    });

    return List.from(jsonDecode(result)).map((e) => TrendLocation.fromJson(e)).toList(growable: false);
  }

  static Future<List<Trends>> getTrends(int location) async {
    var result = await _cache.getOrCreateAsJSON('trends.$location', const Duration(minutes: 2), () async {
      var trends = await _twitterApi.trendsService.place(id: location);

      return jsonEncode(trends.map((e) => e.toJson()).toList());
    });

    return List.from(jsonDecode(result)).map((e) => Trends.fromJson(e)).toList(growable: false);
  }

  static Future<PostPage> getHomePosts({String? cursor}) async {
    final uri = Uri.https('x.com', '/i/api/graphql/gAjp1FPX2H4BOg7InW6LUA/HomeTimeline', {
      "variables": jsonEncode({
        "count": 20,
        "cursor": ?cursor,
        "includePromotedContent": true,
        // Only sent by the website when the timeline is first opened
        if (cursor == null) "requestContext": "launch",
        "withCommunity": true,
      }),
      "features": jsonEncode(_timelineFeatures),
      "fieldToggles": jsonEncode({"withPayments": false}),
    });
    return parseHomePosts(await _get(uri));
  }

  static const _postsVariables = {
    "includePromotedContent": true,
    "withQuickPromoteEligibilityTweetFields": true,
    "withVoice": true,
  };

  static const _mediaVariables = {
    "includePromotedContent": false,
    "withClientEventToken": false,
    "withBirdwatchNotes": false,
    "withVoice": true,
  };

  static ({String path, Map<String, Object> variables}) _userTimeline(ProfileTab tab) => switch (tab) {
    ProfileTab.media => (path: "/i/api/graphql/_p8I37DFdQ7nwUfwmjpu2Q/UserVideoTimeline", variables: _mediaVariables),
    ProfileTab.photos => (path: "/i/api/graphql/qoIf8Yc1tRoLCwdnbrS56g/UserPhotoTimeline", variables: _mediaVariables),
    ProfileTab.postsAndReplies => (
      path: "/i/api/graphql/JttRpZ1SFc67ffAiIdivOw/UserTweetsAndReplies",
      variables: {..._postsVariables, "withCommunity": true},
    ),
    ProfileTab.posts || ProfileTab.saved => (path: "/i/api/graphql/keNl-IeO-93-eEGwf92lug/UserOriginalsTimeline", variables: _postsVariables),
  };

  /// The posts of a tab of a profile, with the pinned ones on top of the first page.
  static Future<PostPage> getUserPosts(String id, ProfileTab tab, {String? cursor, int count = 10}) async {
    final timeline = _userTimeline(tab);
    final uri = Uri.https('x.com', timeline.path, {
      "variables": jsonEncode({...timeline.variables, "userId": id, "count": count, "cursor": ?cursor}),
      "features": jsonEncode(_timelineFeatures),
      "fieldToggles": jsonEncode({"withPayments": false, "withArticlePlainText": false}),
    });
    return parseUserPosts(await _get(uri), withPinned: cursor == null);
  }

  static Future<Json> getBroadcastDetails(String key) =>
      _get(Uri.https('twitter.com', '/i/api/1.1/live_video_stream/status/$key'));

  static const Map<String, bool> _spaceFeatures = {
    "spaces_2022_h2_spaces_communities": true,
    "spaces_2022_h2_clipping": true,
    "creator_subscriptions_tweet_preview_api_enabled": true,
    "profile_label_improvements_pcf_label_in_post_enabled": true,
    "responsive_web_profile_redirect_enabled": true,
    "rweb_tipjar_consumption_enabled": false,
    "verified_phone_label_enabled": false,
    "premium_content_api_read_enabled": false,
    "communities_web_enable_tweet_community_results_fetch": true,
    "c9s_tweet_anatomy_moderator_badge_enabled": true,
    "responsive_web_grok_analyze_button_fetch_trends_enabled": false,
    "responsive_web_grok_analyze_post_followups_enabled": true,
    "rweb_cashtags_composer_attachment_enabled": true,
    "responsive_web_jetfuel_frame": true,
    "rweb_sports_post_context_enabled": false,
    "responsive_web_grok_share_attachment_enabled": true,
    "responsive_web_grok_annotations_enabled": true,
    "articles_preview_enabled": true,
    "responsive_web_edit_tweet_api_enabled": true,
    "rweb_conversational_replies_downvote_enabled": false,
    "graphql_is_translatable_rweb_tweet_is_translatable_enabled": true,
    "view_counts_everywhere_api_enabled": true,
    "longform_notetweets_consumption_enabled": true,
    "responsive_web_twitter_article_tweet_consumption_enabled": true,
    "content_disclosure_indicator_enabled": true,
    "content_disclosure_ai_generated_indicator_enabled": true,
    "responsive_web_grok_show_grok_translated_post": true,
    "responsive_web_grok_analysis_button_from_backend": true,
    "post_ctas_fetch_enabled": true,
    "x_elections_post_context_enabled": true,
    "rweb_cashtags_enabled": true,
    "freedom_of_speech_not_reach_fetch_enabled": true,
    "standardized_nudges_misinfo": true,
    "tweet_with_visibility_results_prefer_gql_limited_actions_policy_enabled": true,
    "longform_notetweets_rich_text_read_enabled": true,
    "longform_notetweets_inline_media_enabled": false,
    "responsive_web_nested_quote_preview_enabled": true,
    "responsive_web_grok_image_annotation_enabled": true,
    "responsive_web_grok_imagine_annotation_enabled": true,
    "responsive_web_made_on_x_label_enabled": false,
    "responsive_web_graphql_timeline_navigation_enabled": true,
    "responsive_web_grok_community_note_auto_translation_is_enabled": true,
  };

  static Future<Space> getSpace(String id) async {
    final uri = Uri.https('x.com', '/i/api/graphql/zm3JmUpYWDXIUsf_33-ZrA/AudioSpaceById', {
      'variables': jsonEncode({'id': id, 'isMetatagsQuery': false, 'withReplays': true, 'withListeners': true}),
      'features': jsonEncode(_spaceFeatures),
    });
    return Space.fromGraphql(await _get(uri)) ?? (throw NotFoundException());
  }

  static Future<String> getSpacePlaylist(String mediaKey) async {
    final source = (await getBroadcastDetails(mediaKey))['source'];
    return source?['noRedirectPlaybackUrl'] as String? ?? source?['location'] as String? ?? (throw NotFoundException());
  }
}

/// A tab of posts on a community page.
enum CommunityRanking {
  top('Relevance'),
  latest('Recency');

  const CommunityRanking(this.rankingMode);

  final String rankingMode;
}
