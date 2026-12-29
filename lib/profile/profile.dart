import 'dart:math';

import 'package:extended_image/extended_image.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:measure_size/measure_size.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/network_badge.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/network/profile_tab.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/media.dart';
import 'package:quax/profile/_media_grid.dart';
import 'package:quax/profile/_profile_metadata.dart';
import 'package:quax/profile/_saved.dart';
import 'package:quax/profile/_tweets.dart';
import 'package:quax/profile/profile_arguments.dart';
import 'package:quax/profile/profile_model.dart';
import 'package:quax/profile/profile_skeleton.dart';
import 'package:quax/search/search_arguments.dart';
import 'package:quax/subscriptions/follow_button.dart';
import 'package:quax/subscriptions/users_model.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/page_tab_bar.dart';
import 'package:quax/ui/pills.dart';
import 'package:quax/ui/post_text_spans.dart';
import 'package:quax/ui/sensitive_notice.dart';
import 'package:quax/ui/share_link_button.dart';
import 'package:quax/ui/skeleton_builder.dart';
import 'package:quax/ui/user_avatar.dart';
import 'package:quax/utils/image_urls.dart';

String profileTabTitle(L10n l10n, ProfileTab tab) => switch (tab) {
  ProfileTab.posts => l10n.tweets,
  ProfileTab.postsAndReplies => l10n.replies,
  ProfileTab.photos => l10n.photos,
  ProfileTab.media => l10n.videos,
  ProfileTab.saved => l10n.saved,
};

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final arguments = ModalRoute.of(context)!.settings.arguments as ProfileScreenArguments;
    return Provider(
      create: (context) {
        final subscriptions = context.read<SubscriptionsModel>();
        return ProfileModel(arguments.network, arguments.account)
          ..observer(onState: (profile) => subscriptions.refreshSubscriptions([profile.author]))
          ..load();
      },
      child: _ProfileScreen(tab: arguments.tab),
    );
  }
}

class _ProfileScreen extends StatelessWidget {
  final ProfileTab? tab;

  const _ProfileScreen({required this.tab});

  @override
  Widget build(BuildContext context) {
    final model = context.read<ProfileModel>();
    final initialTab =
        tab ?? ProfileTab.values.byName(PrefService.of(context, listen: false).get(optionDefaultProfileTab));
    return Scaffold(
      body: SkeletonBuilder<ProfileModel, Profile>(
        store: model,
        onError: (_, error) => FullPageErrorWidget(
          error: error,
          stackTrace: null,
          prefix: (l10n) => l10n.unable_to_load_the_profile,
          profileUrl: model.url,
          onRetry: model.load,
        ),
        onLoading: (_) => ProfileSkeleton(tab: initialTab, tabCount: model.network.profileTabs.length + 1),
        onState: (_, profile) => ProfileScreenBody(network: model.network, profile: profile, initialTab: initialTab),
      ),
    );
  }
}

class ProfileScreenBody extends StatefulWidget {
  final SocialNetwork network;
  final Profile profile;
  final ProfileTab initialTab;

  const ProfileScreenBody({super.key, required this.network, required this.profile, required this.initialTab});

  @override
  State<StatefulWidget> createState() => _ProfileScreenBodyState();
}

class _ProfileScreenBodyState extends State<ProfileScreenBody> with TickerProviderStateMixin {
  static const defaultHeight = 256.12345;

  final GlobalKey<NestedScrollViewState> nestedScrollViewKey = GlobalKey();

  late final List<ProfileTab> _tabs = [...widget.network.profileTabs, ProfileTab.saved];
  late TabController _tabController;

  bool _showBackToTopButton = false;

  double headerHeight = defaultHeight;
  bool headerResized = false;


  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      var nestedScrollViewState = nestedScrollViewKey.currentState;
      if (nestedScrollViewState == null) {
        return;
      }

      nestedScrollViewState.innerController.addListener(_listen);
    });

    _tabController = TabController(
      length: _tabs.length,
      vsync: this,
      // A network may not have the tab of the settings
      initialIndex: max(0, _tabs.indexOf(widget.initialTab)),
    );
  }

  @override
  void dispose() {
    nestedScrollViewKey.currentState?.innerController.removeListener(_listen);
    _tabController.dispose();

    super.dispose();
  }

  void _listen() {
    var nestedScrollViewState = nestedScrollViewKey.currentState;
    if (nestedScrollViewState == null) {
      return;
    }

    if (!nestedScrollViewState.innerController.hasClients) {
      return;
    }

    // Show the "scroll to top" button if we scroll down a bit, and hide it if we go back above
    if (nestedScrollViewState.innerController.positions.any((element) => element.pixels >= 400)) {
      if (!_showBackToTopButton) {
        setState(() {
          _showBackToTopButton = true;
        });
      }
    } else {
      if (_showBackToTopButton) {
        setState(() {
          _showBackToTopButton = false;
        });
      }
    }
  }

  void _onHeaderResized(Size size) {
    setState(() {
      headerHeight = size.height;
      headerResized = true;
    });
  }

  void _scrollToTop() {
    // We scroll the outer controller (the whole nested scroll view and children) to the top
    // TODO: No animation due to Flutter crashing on huge lists (https://github.com/flutter/flutter/issues/52207) (#607)
    nestedScrollViewKey.currentState?.outerController.jumpTo(0);
  }

  Widget _postsOrProtected(Widget posts) => widget.profile.postsHidden
      ? SingleChildScrollView(
          child: StatusCard(
              icon: Icons.lock_outline,
              title: L10n.current.protected_posts_title,
              details: L10n.current.protected_posts_message(widget.profile.author.handle),
              actions: const [],
              level: StatusLevel.info))
      : _unlessSensitive(posts);

  Widget _unlessSensitive(Widget posts) => Consumer<TweetContextState>(
    child: posts,
    builder: (context, model, child) => model.hideSensitive && widget.profile.sensitive
        ? SingleChildScrollView(child: SensitiveNotice(details: L10n.of(context).possibly_sensitive_profile))
        : child!,
  );

  Widget _content(ProfileTab tab) => switch (tab) {
    ProfileTab.posts || ProfileTab.postsAndReplies => _postsOrProtected(
      ProfileTweets(author: widget.profile.author, load: _loader(tab)),
    ),
    ProfileTab.photos || ProfileTab.media => _postsOrProtected(
      ProfileMediaGrid(author: widget.profile.author, load: _loader(tab), photos: tab == ProfileTab.photos),
    ),
    ProfileTab.saved => _unlessSensitive(ProfileSaved(author: widget.profile.author)),
  };

  PostLoader _loader(ProfileTab tab) => widget.network.profilePosts(widget.profile.author, tab);

  void _openPicture(String url) => Navigator.push(
    context,
    MediaViewRoute(
      builder: (context) => TweetMediaView(
        initialIndex: 0,
        media: [Photo(url)],
        username: widget.profile.author.handle,
        tweetMedia: false,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final SocialNetwork network = widget.network;
    final Profile profile = widget.profile;
    final Author author = profile.author;
    // The store starts without any profile
    if (author.id.isEmpty) return const SizedBox.shrink();

    // Make the app bar height the correct aspect ratio based on the header image size (1500x500)
    var deviceSize = MediaQuery.sizeOf(context);
    var bannerHeight = deviceSize.width * (500 / 1500);

    // The flexible space starts behind the status bar, so these offsets must not depend on its height
    var profileImageTop = bannerHeight - 44;
    var profileActionsTop = bannerHeight + 8;
    var profileStuffTop = bannerHeight + 48;

    var theme = Theme.of(context);

    var banner = profile.bannerUrl;
    var bannerImage = banner == null
        ? Container(height: bannerHeight, color: theme.colorScheme.surfaceContainerHigh)
        : Semantics(
            button: true,
            label: L10n.of(context).profile_banner,
            child: GestureDetector(
              child: ExtendedImage.network(banner, fit: BoxFit.cover, width: deviceSize.width, height: bannerHeight),
              onTap: () => _openPicture(banner),
            ),
          );

    // The expanded app bar must hold the header and the tab bar; SliverAppBar adds the status bar height itself
    var appBarHeight = profileStuffTop + 16 + headerHeight + kToolbarHeight - MediaQuery.paddingOf(context).top;

    return Scaffold(
      body: Stack(children: [
        ExtendedNestedScrollView(
          key: nestedScrollViewKey,
          onlyOneScrollInBody: true,
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              SliverAppBar(
                  expandedHeight: appBarHeight,
                  floating: true,
                  pinned: true,
                  snap: false,
                  forceElevated: innerBoxIsScrolled,
                  automaticallyImplyLeading: false,
                  bottom: AppBar(
                      automaticallyImplyLeading: false,
                      backgroundColor: theme.colorScheme.surface,
                      flexibleSpace: FullWidthTabBar(
                        controller: _tabController,
                        names: [for (final tab in _tabs) profileTabTitle(L10n.of(context), tab)],
                      )),
                  flexibleSpace: FlexibleSpaceBar(
                    centerTitle: true,
                    background: SafeArea(
                      top: false,
                      child: Stack(children: <Widget>[
                        Container(alignment: Alignment.topCenter, child: bannerImage),
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Flexible(
                                child: Container(
                                  margin: EdgeInsets.fromLTRB(16, profileStuffTop, 16, 0),
                                  child: MeasureSize(onChange: _onHeaderResized, child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(author.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
                                          ),
                                          if (author.verified) const SizedBox(width: 6),
                                          if (author.verified)
                                            Icon(Icons.verified, size: 24, color: theme.colorScheme.primary),
                                          if (profile.isProtected) const SizedBox(width: 6),
                                          if (profile.isProtected)
                                            Icon(Icons.lock, size: 24, color: theme.colorScheme.primary)
                                        ],
                                      ),
                                      if (author.handle.isNotEmpty) Container(
                                        margin: const EdgeInsets.only(bottom: 8),
                                        child: Row(children: [
                                          Flexible(
                                            child: Text('@${author.handle}',
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                    fontSize: 14,
                                                    color: theme.colorScheme.onSurfaceVariant)),
                                          ),
                                          NetworkBadge(network),
                                        ]),
                                      ),
                                      if (!profile.bio.isBlank)
                                        Container(
                                              margin: const EdgeInsets.only(bottom: 8),
                                              child: PostTextSpans(
                                                text: profile.bio,
                                                network: network,
                                                builder: (_, spans) => SelectableText.rich(
                                                  minLines: 1,
                                                  maxLines: 5,
                                                  TextSpan(
                                                    style: TextStyle(height: 1.4, color: theme.colorScheme.onSurface),
                                                    children: spans,
                                                  ),
                                                ),
                                              )),
                                      ProfileMetadata(network: network, profile: profile),
                                    ],
                                  )),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          alignment: Alignment.topRight,
                          margin: EdgeInsets.fromLTRB(128, profileActionsTop, 16, 16),
                          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            if (network.search?.postsOf(author) case final posts?) DiscButton(
                              icon: Icons.search,
                              label: L10n.of(context).search,
                              onPressed: () => openSearch(
                                context,
                                SearchArguments(
                                  network,
                                  SearchTab.latest,
                                  focusInputOnOpen: true,
                                  query: '$posts ',
                                ),
                              ),
                            ),
                            ShareLinkButton(network.profileUrl(profile)),
                            const SizedBox(width: 6),
                            Flexible(child: FollowButton(subscription: UserSubscription.of(author))),
                          ]),
                        ),
                        Container(
                          alignment: Alignment.topLeft,
                          margin: EdgeInsets.fromLTRB(16, profileImageTop, 16, 16),
                          child: CircleAvatar(
                            radius: 50,
                            backgroundColor: theme.colorScheme.surface,
                            child: Semantics(
                              button: true,
                              label: L10n.of(context).profile_picture,
                              child: GestureDetector(
                                onTap: switch (author.avatarUrl) {
                                  final url? => () => _openPicture(avatarUrl(url, large: true)),
                                  null => null,
                                },
                                child: UserAvatar(uri: author.avatarUrl, size: 96),
                              ),
                            ),
                          ),
                        )
                      ]),
                    ),
                  ))
            ];
          },
          body: TweetContextScope(
            child: TabBarView(
              controller: _tabController,
              children: _tabs.map(_content).toList(),
            ),
          ),
        ),

        // If we haven't resized the description widget yet, display an overlay container so we don't see the resize
        // TODO: This flickers
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          child: headerResized
              ? Container(key: const Key('loaded'))
              : Container(
                  key: const Key('waiting'),
                  height: double.infinity,
                  color: theme.colorScheme.surface,
                ),
        )
      ]),
      floatingActionButton: _showBackToTopButton == false
          ? null
          : FloatingActionButton(
              onPressed: _scrollToTop,
              child: Icon(Icons.arrow_upward, semanticLabel: L10n.of(context).scroll_to_top),
            ),
    );
  }
}
