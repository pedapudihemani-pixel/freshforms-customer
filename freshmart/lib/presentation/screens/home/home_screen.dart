import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../blocs/address/address_bloc.dart';
import '../../../blocs/address/address_event.dart';
import '../../../blocs/address/address_state.dart';
import '../../../blocs/auth/auth_bloc.dart';
import '../../../blocs/auth/auth_state.dart';
import '../../../blocs/notification/notification_bloc.dart';
import '../../../blocs/notification/notification_state.dart';
import '../../../blocs/product/product_bloc.dart';
import '../../../blocs/product/product_event.dart';
import '../../../blocs/product/product_state.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/services/firebase_notification_service.dart';
import '../../../core/services/google_maps_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_animations.dart';
import '../../../core/utils/page_transitions.dart';
import '../../../data/models/banner_model.dart';
import '../../../data/models/category_model.dart';
import '../../widgets/banner_carousel.dart';
import '../../widgets/category_item.dart';
import '../../widgets/location_bottom_sheet.dart';
import '../../widgets/product_card.dart';
import '../../widgets/search_bar_widget.dart';
import '../../widgets/profile_drawer.dart';
import '../../widgets/auth/login_prompt_sheet.dart';
import '../category/categories_screen.dart';
import '../category/product_list_screen.dart';
import '../notifications/notifications_screen.dart';
import '../../../core/utils/app_navigation.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _locationLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final prodState = context.read<ProductBloc>().state;
      if (prodState is ProductLoaded && prodState.allProducts.isEmpty) {
        context.read<ProductBloc>().add(LoadProductsEvent());
      }
      _initPermissionsAndLocation();
    });
  }

  static bool _permissionsRequested = false;

  Future<void> _initPermissionsAndLocation() async {
    if (!_permissionsRequested) {
      _permissionsRequested = true;
      // 1. Show Notification permission popup first (on Home page, not Splash)
      try {
        await FirebaseNotificationService.instance.requestNotificationPermission();
      } catch (_) {}
    }

    // 2. Show Location permission popup after Notification permission
    await _requestLocation();
  }

  Future<void> _requestLocation() async {
    try {
      if (mounted) setState(() => _locationLoading = true);

      final position = await GoogleMapsService.instance.getCurrentPosition();
      if (position == null) {
        if (mounted) setState(() => _locationLoading = false);
        return;
      }

      final place = await GoogleMapsService.instance.reverseGeocode(
        position.latitude,
        position.longitude,
      );

      final locality = place != null && place.locality.trim().isNotEmpty
          ? place.locality.trim()
          : (place?.streetAddress.trim().isNotEmpty == true
              ? place!.streetAddress.trim()
              : 'MVP Colony');
      final city = place != null && place.city.trim().isNotEmpty
          ? place.city.trim()
          : 'Visakhapatnam';
      if (mounted) {
        context.read<AddressBloc>().add(
              SetCurrentLocationEvent(
                locality: locality,
                subLocality: city,
                latitude: position.latitude,
                longitude: position.longitude,
                houseNumber: place?.houseNumber ?? '',
                postalCode: place?.postalCode.isNotEmpty == true
                    ? place!.postalCode
                    : '530017',
                state: place?.state.isNotEmpty == true
                    ? place!.state
                    : 'Andhra Pradesh',
              ),
            );
        setState(() => _locationLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _locationLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      drawer: const ProfileDrawer(),
      backgroundColor: const Color(0xFFF6F8FB),
      body: PageEntranceWrapper(
        child: SafeArea(
          top: false,
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async {
              context.read<ProductBloc>().add(LoadProductsEvent());
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
              // ── Simple White Top Bar (Previous Style) ─────────────────
              SliverToBoxAdapter(
                child: Container(
                  color: Colors.white,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    MediaQuery.of(context).padding.top + 2,
                    16,
                    6,
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // ── Menu Icon Button (Opens Drawer) ───────────────
                          GestureDetector(
                            onTap: () {
                              _scaffoldKey.currentState?.openDrawer();
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: const Icon(
                                Icons.menu_rounded,
                                color: Color(0xFF1E293B),
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),

                          // Location column (tappable - 2 lines: Title + Address)
                          Expanded(
                            child: GestureDetector(
                              onTap: () => LocationBottomSheet.show(context),
                              behavior: HitTestBehavior.opaque,
                              child: BlocBuilder<AddressBloc, AddressState>(
                                builder: (context, addrState) {
                                  // GPS loading shimmer
                                  if (_locationLoading) {
                                    return const Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ShimmerBox(
                                            width: 110,
                                            height: 12,
                                            borderRadius: 3),
                                        SizedBox(height: 3),
                                        ShimmerBox(
                                            width: 140,
                                            height: 10,
                                            borderRadius: 3),
                                      ],
                                    );
                                  }

                                  String title = 'Deliver to Home';
                                  String address = 'Tap to set location';

                                  if (addrState is AddressLoaded &&
                                      addrState.selectedAddress != null) {
                                    final sel = addrState.selectedAddress!;
                                    final isGps = sel.id == 'addr_gps';
                                    title = isGps
                                        ? 'Current Location'
                                        : 'Deliver to ${sel.title}';
                                    address = [
                                      if (sel.streetAddress.trim().isNotEmpty)
                                        sel.streetAddress.trim(),
                                      if (sel.city.trim().isNotEmpty &&
                                          !sel.streetAddress
                                              .toLowerCase()
                                              .contains(
                                                  sel.city.trim().toLowerCase()))
                                        sel.city.trim(),
                                    ].join(', ');
                                    if (address.isEmpty) {
                                      address = sel.fullAddress;
                                    }
                                    if (address.toLowerCase().contains('lat') ||
                                        RegExp(r'\d+\.\d+.*,.*\d+\.\d+')
                                            .hasMatch(address)) {
                                      address =
                                          'MVP Colony, Visakhapatnam';
                                    }
                                  }

                                  return Align(
                                    alignment: Alignment.centerLeft,
                                    child: AnimatedSwitcher(
                                      duration: const Duration(
                                          milliseconds: 250),
                                      layoutBuilder: (currentChild,
                                              previousChildren) =>
                                          Stack(
                                        alignment: Alignment.centerLeft,
                                        children: <Widget>[
                                          ...previousChildren,
                                          if (currentChild != null)
                                            currentChild,
                                        ],
                                      ),
                                      child: Column(
                                        key: ValueKey('$title-$address'),
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.location_on_rounded,
                                                size: 14,
                                                color: AppColors.primary,
                                              ),
                                              const SizedBox(width: 3),
                                              Flexible(
                                                child: Text(
                                                  title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight:
                                                        FontWeight.w800,
                                                    color: Color(0xFF1E293B),
                                                    letterSpacing: -0.2,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 2),
                                              const Icon(
                                                Icons
                                                    .keyboard_arrow_down_rounded,
                                                size: 16,
                                                color: Color(0xFF64748B),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 1),
                                          Text(
                                            address,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500,
                                              color: Color(0xFF64748B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Notifications bell (unread badge)
                          const _NotificationBell(),
                          const SizedBox(width: 8),

                          // Logo chip (clean brand display, no drawer trigger)
                          Container(
                            height: 36,
                            width: 36,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                  color: const Color(0xFFE5E7EB)),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.04),
                                  blurRadius: 5,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: Image.asset(
                                AppAssets.logo,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => const Icon(
                                    Icons.shopping_bag,
                                    color: AppColors.primary,
                                    size: 18),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 6),

                      // Search Bar
                      SearchBarWidget(
                        readOnly: true,
                        onTap: () {
                          AppNav.push(
                            context,
                            SmoothPageRoute(
                              page: const ProductListScreen(
                                initialCategoryId: 'all',
                                categoryTitle: 'Search Products',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 8)),

              // Banner Carousel
              SliverToBoxAdapter(
                child: ScrollFadeIn(
                  delay: const Duration(milliseconds: 80),
                  child: BlocBuilder<ProductBloc, ProductState>(
                    buildWhen: (prev, next) =>
                        prev.runtimeType != next.runtimeType ||
                        (prev is ProductLoaded &&
                            next is ProductLoaded &&
                            prev.banners != next.banners),
                    builder: (context, state) {
                      final banners = state is ProductLoaded
                          ? state.banners
                          : const <BannerModel>[];
                      return BannerCarousel(banners: banners);
                    },
                  ),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 14)),

            // ── Top Categories Header + Underline Bar ─────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ScrollFadeIn(
                  delay: const Duration(milliseconds: 120),
                  child: _ModernSectionHeader(
                    title: 'Top Categories',
                    subtitle: 'Fresh veggies, fruits & groceries',
                    actionText: 'View All',
                    accent: AppColors.primary,
                    onActionTap: () {
                      AppNav.push(
                        context,
                        SmoothPageRoute(
                            page: const CategoriesScreen()),
                      );
                    },
                  ),
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 12)),

            // Top Categories Horizontal Slider (larger height for new cards)
            SliverToBoxAdapter(
              child: ScrollFadeIn(
                delay: const Duration(milliseconds: 160),
                slideFrom: const Offset(20, 0),
                child: SizedBox(
                  height: 112,
                  child: BlocBuilder<ProductBloc, ProductState>(
                    buildWhen: (prev, next) =>
                        prev.runtimeType != next.runtimeType ||
                        (prev is ProductLoaded &&
                            next is ProductLoaded &&
                            prev.categories != next.categories),
                    builder: (context, state) {
                      final categories = state is ProductLoaded
                          ? state.categories
                          : const <CategoryModel>[];
                      return ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        itemCount: categories.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 14),
                        itemBuilder: (context, index) {
                          final cat = categories[index];
                          return StaggeredItem(
                            index: index,
                            baseDelay: const Duration(milliseconds: 40),
                            slideFrom: const Offset(0, 12),
                            child: CategoryItem(category: cat),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),

            // ── Best Offers Section (Header + Horizontal List) ────────────
            SliverToBoxAdapter(
              child: BlocBuilder<ProductBloc, ProductState>(
                builder: (context, state) {
                  if (state is ProductLoaded && state.bestOffers.isEmpty) {
                    return const SizedBox.shrink();
                  }

                  final cardWidth =
                      (MediaQuery.of(context).size.width - 32 - 14) / 2;
                  final cardHeight = cardWidth / 0.67;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 22),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: ScrollFadeIn(
                          delay: const Duration(milliseconds: 100),
                          child: _ModernSectionHeader(
                            title: 'Best Offers 🔥',
                            subtitle: 'Huge discounts up to 50% off',
                            actionText: 'Shop Now',
                            accent: const Color(0xFFFF6B35),
                            onActionTap: () {
                              AppNav.push(
                                context,
                                SmoothPageRoute(
                                  page: const ProductListScreen(
                                    initialCategoryId: 'all',
                                    categoryTitle: 'Best Offers',
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (state is ProductLoaded)
                        ScrollFadeIn(
                          slideFrom: const Offset(20, 0),
                          child: SizedBox(
                            height: cardHeight,
                            child: ListView.separated(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16),
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              itemCount: state.bestOffers.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 14),
                              itemBuilder: (context, index) {
                                return StaggeredItem(
                                  index: index,
                                  baseDelay: const Duration(milliseconds: 50),
                                  slideFrom: const Offset(0, 16),
                                  child: SizedBox(
                                    width: cardWidth,
                                    height: cardHeight,
                                    child: ProductCard(
                                      product: state.bestOffers[index],
                                      heroTag:
                                          'offer_${state.bestOffers[index].id}',
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          height: cardHeight,
                          child: ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            scrollDirection: Axis.horizontal,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: 4,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 14),
                            itemBuilder: (_, __) => SizedBox(
                              width: cardWidth,
                              child: const ShimmerProductCard(),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 22)),

            // ── Popular Products Header (Deep Ink Blue accent) ────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ScrollFadeIn(
                  delay: const Duration(milliseconds: 80),
                  child: BlocBuilder<AddressBloc, AddressState>(
                    builder: (context, addrState) {
                      final city = addrState is AddressLoaded
                          ? (addrState.selectedAddress?.city.trim() ?? '')
                          : '';
                      return _ModernSectionHeader(
                        title: city.isNotEmpty
                            ? 'Popular in $city'
                            : 'Popular Products',
                        subtitle: 'Most ordered items today',
                        actionText: 'See More',
                        accent: const Color(0xFF0F172A),
                        onActionTap: () {
                          AppNav.push(
                            context,
                            SmoothPageRoute(
                              page: const ProductListScreen(
                                initialCategoryId: 'all',
                                categoryTitle: 'Popular Products',
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),

            // Popular Products 2-Column Grid
            SliverToBoxAdapter(
              child: const SizedBox(height: 12),
            ),
            BlocBuilder<ProductBloc, ProductState>(
              builder: (context, state) {
                if (state is ProductLoaded) {
                  final products = state.allProducts.take(8).toList();
                  return SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverGrid(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        childAspectRatio: 0.67,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => StaggeredItem(
                          index: index,
                          baseDelay: const Duration(milliseconds: 45),
                          slideFrom: const Offset(0, 20),
                          child: ProductCard(product: products[index]),
                        ),
                        childCount: products.length,
                      ),
                    ),
                  );
                }
                return SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      childAspectRatio: 0.67,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => ShimmerProductCard(),
                      childCount: 6,
                    ),
                  ),
                );
              },
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 90)),
          ],
        ),
        ),
      ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// _NotificationBell — header icon with live unread count
// ═══════════════════════════════════════════════════════════════════════════

class _NotificationBell extends StatelessWidget {
  const _NotificationBell();

  void _open(BuildContext context) {
    final authState = context.read<AuthBloc>().state;
    if (authState is! AuthenticatedState) {
      showLoginRequiredSheet(
        context,
        title: 'Please sign in to continue',
        subtitle: 'Log in to see your order updates and exclusive offers.',
      );
      return;
    }
    AppNav.push(
      context,
      SmoothPageRoute(page: const NotificationsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<NotificationBloc, NotificationState>(
      buildWhen: (p, c) => p.unreadCount != c.unreadCount,
      builder: (context, state) {
        final count = state.unreadCount;
        return GestureDetector(
          onTap: () => _open(context),
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Icon(
                    count > 0
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_none_rounded,
                    color: const Color(0xFF1E293B),
                    size: 20,
                  ),
                ),
                if (count > 0)
                  Positioned(
                    top: -5,
                    right: -5,
                    child: AnimatedBadgePop(
                      show: true,
                      child: Container(
                        constraints:
                            const BoxConstraints(minWidth: 18, minHeight: 18),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          count > 99 ? '99+' : '$count',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// _ModernSectionHeader — Swiggy/Blinkit style section title with accent bar
// ═══════════════════════════════════════════════════════════════════════════

class _ModernSectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final String actionText;
  final Color accent;
  final VoidCallback? onActionTap;

  const _ModernSectionHeader({
    required this.title,
    required this.subtitle,
    required this.actionText,
    required this.accent,
    this.onActionTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Vertical accent bar (2px x 24px) + title column
        Container(
          width: 3.2,
          height: 24,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [accent, accent.withOpacity(0.65)],
            ),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                  letterSpacing: -0.15,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
        // View all button (capsule pill)
        PressableScale(
          pressScale: 0.95,
          onTap: onActionTap,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: accent.withOpacity(0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: accent.withOpacity(0.18), width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  actionText,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 10,
                  color: accent,
                  weight: 900,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
