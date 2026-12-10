import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../blocs/address/address_bloc.dart';
import '../../blocs/address/address_state.dart';
import '../../blocs/auth/auth_bloc.dart';
import '../../blocs/auth/auth_event.dart';
import '../../blocs/auth/auth_state.dart';
import '../../blocs/order/order_bloc.dart';
import '../../blocs/order/order_state.dart';
import '../../blocs/product/product_bloc.dart';
import '../../blocs/product/product_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/app_ui.dart';
import '../../core/utils/page_transitions.dart';
import '../../data/repositories/store_settings_repository.dart';
import '../screens/address/address_selection_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/order/my_orders_screen.dart';
import '../screens/profile/coupons_offers_screen.dart';
import '../screens/profile/edit_profile_screen.dart';
import '../screens/profile/wishlist_screen.dart';
import 'auth/change_password_sheet.dart';
import 'auth/login_prompt_sheet.dart';
import 'profile_avatar_widget.dart';
import '../../core/utils/app_navigation.dart';

class ProfileDrawer extends StatelessWidget {
  const ProfileDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(6)),
      ),
      child: SafeArea(
        child: BlocBuilder<AuthBloc, AuthState>(
          builder: (context, authState) {
            final bool isLoggedIn = authState is AuthenticatedState;
            String name = '';
            String firstName = '';
            String lastName = '';
            String phone = '';
            String email = '';

            if (authState is AuthenticatedState) {
              name = authState.user.name.trim();
              firstName = authState.user.firstName.trim();
              lastName = authState.user.lastName.trim();
              if (firstName.isEmpty && name.isNotEmpty) {
                final parts = name.split(RegExp(r'\s+'));
                firstName = parts.first;
                lastName = parts.length > 1 ? parts.sublist(1).join(' ') : '';
              }
              phone = authState.user.phone.trim().isEmpty
                  ? ''
                  : (authState.user.phone.trim().startsWith('+91')
                      ? authState.user.phone.trim()
                      : '+91 ${authState.user.phone.trim()}');
              email = authState.user.email.trim();
            }

            final String displayHeading = isLoggedIn
                ? (name.isNotEmpty
                    ? name
                    : (phone.isNotEmpty ? phone : 'My Account'))
                : 'Welcome, Guest!';

            return Column(
              children: [
                // ─── Header: Premium Gradient User / Guest Profile ─────────
                Container(
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF0C831F),
                        Color(0xFF085E16),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0C831F).withOpacity(0.25),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          // Avatar
                          ProfileAvatarWidget(
                            imageUrl:
                                isLoggedIn ? authState.user.profilePic : null,
                            size: 52,
                            iconSize: 30,
                            borderColor: Colors.white.withOpacity(0.8),
                            borderWidth: 2,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.12),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          const SizedBox(width: 14),
                          // Name & details (Logged In vs Guest)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayHeading,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Manrope',
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                if (isLoggedIn) ...[
                                  if (phone.isNotEmpty)
                                    Text(
                                      phone,
                                      style: TextStyle(
                                        fontFamily: 'Manrope',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white.withOpacity(0.9),
                                      ),
                                    ),
                                  if (email.isNotEmpty)
                                    Text(
                                      email,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Manrope',
                                        fontSize: 11.5,
                                        color: Colors.white.withOpacity(0.75),
                                      ),
                                    ),
                                ] else ...[
                                  Text(
                                    'Sign in to track orders, save addresses & unlock offers',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Manrope',
                                      fontSize: 11.5,
                                      height: 1.35,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.white.withOpacity(0.88),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: isLoggedIn
                            ? MainAxisAlignment.spaceBetween
                            : MainAxisAlignment.end,
                        children: [
                          if (isLoggedIn) ...[
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.verified_rounded,
                                      size: 13,
                                      color: Color(0xFF86EFAC),
                                    ),
                                    SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        'Freshies Farms Member',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        softWrap: false,
                                        style: TextStyle(
                                          fontFamily: 'Manrope',
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          GestureDetector(
                            onTap: () {
                              Navigator.pop(context);
                              if (isLoggedIn) {
                                AppNav.push(
                                  context,
                                  SmoothPageRoute(
                                    page: EditProfileScreen(
                                      firstName: firstName,
                                      lastName: lastName,
                                      phone: phone,
                                      email: email,
                                    ),
                                  ),
                                );
                              } else {
                                AppNav.push(
                                  context,
                                  SmoothPageRoute(page: const LoginScreen()),
                                );
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isLoggedIn
                                        ? Icons.edit_rounded
                                        : Icons.login_rounded,
                                    size: 12,
                                    color: const Color(0xFF0C831F),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    isLoggedIn
                                        ? 'Edit Profile'
                                        : 'Login / Sign Up',
                                    style: const TextStyle(
                                      fontFamily: 'Manrope',
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0C831F),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // ─── Scrollable Menu & Sections ─────────────────────────────
                Expanded(
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    children: [
                      // Quick Stats Row
                      Row(
                        children: [
                          Expanded(
                            child: BlocBuilder<OrderBloc, OrderState>(
                              builder: (context, state) {
                                int count = 0;
                                if (state is OrdersLoaded) {
                                  count = state.orders.length;
                                }
                                return _buildStatCard(
                                  icon: Icons.receipt_long_rounded,
                                  color: AppColors.primary,
                                  title: '$count Orders',
                                  onTap: () {
                                    Navigator.pop(context);
                                    if (!isLoggedIn) {
                                      showLoginRequiredSheet(
                                        context,
                                        title: 'Login to view orders',
                                        subtitle:
                                            'Sign in to track your active and past orders.',
                                      );
                                      return;
                                    }
                                    AppNav.push(
                                      context,
                                      SmoothPageRoute(
                                        page: const MyOrdersScreen(),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: BlocBuilder<ProductBloc, ProductState>(
                              builder: (context, state) {
                                int count = 0;
                                if (state is ProductLoaded) {
                                  count = state.wishlistedIds.length;
                                }
                                return _buildStatCard(
                                  icon: Icons.favorite_rounded,
                                  color: const Color(0xFFEF4444),
                                  title: '$count Wishlist',
                                  onTap: () {
                                    Navigator.pop(context);
                                    AppNav.push(
                                      context,
                                      SmoothPageRoute(
                                        page: const WishlistScreen(),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: BlocBuilder<AddressBloc, AddressState>(
                              builder: (context, state) {
                                int count = 0;
                                if (state is AddressLoaded) {
                                  count = state.addresses.length;
                                }
                                return _buildStatCard(
                                  icon: Icons.location_on_rounded,
                                  color: const Color(0xFFF59E0B),
                                  title: '$count Addresses',
                                  onTap: () {
                                    Navigator.pop(context);
                                    AppNav.push(
                                      context,
                                      SmoothPageRoute(
                                        page: const AddressSelectionScreen(),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Section 1: Shopping
                      _sectionHeader('SHOPPING & ACTIVITY'),
                      const SizedBox(height: 6),
                      _menuItem(
                        icon: Icons.receipt_long_outlined,
                        iconColor: AppColors.primary,
                        title: 'My Orders',
                        subtitle: 'Track active, delivered & past orders',
                        onTap: () {
                          Navigator.pop(context);
                          if (!isLoggedIn) {
                            showLoginRequiredSheet(
                              context,
                              title: 'Login to view orders',
                              subtitle:
                                  'Sign in to view and track your active and past orders.',
                            );
                            return;
                          }
                          AppNav.push(
                            context,
                            SmoothPageRoute(page: const MyOrdersScreen()),
                          );
                        },
                      ),
                      _menuItem(
                        icon: Icons.favorite_border_rounded,
                        iconColor: const Color(0xFFEF4444),
                        title: 'Wishlist',
                        subtitle: 'Your saved grocery essentials',
                        onTap: () {
                          Navigator.pop(context);
                          AppNav.push(
                            context,
                            SmoothPageRoute(page: const WishlistScreen()),
                          );
                        },
                      ),
                      _menuItem(
                        icon: Icons.location_on_outlined,
                        iconColor: const Color(0xFFF59E0B),
                        title: 'Delivery Addresses',
                        subtitle: 'Manage saved delivery points',
                        onTap: () {
                          Navigator.pop(context);
                          AppNav.push(
                            context,
                            SmoothPageRoute(
                              page: const AddressSelectionScreen(),
                            ),
                          );
                        },
                      ),
                      _menuItem(
                        icon: Icons.discount_outlined,
                        iconColor: const Color(0xFF8B5CF6),
                        title: 'Offers & Coupons',
                        subtitle: 'Apply discounts & promo codes',
                        onTap: () {
                          Navigator.pop(context);
                          AppNav.push(
                            context,
                            SmoothPageRoute(
                              page: const CouponsOffersScreen(),
                            ),
                          );
                        },
                      ),
                      if (isLoggedIn)
                        _menuItem(
                          icon: Icons.lock_outline_rounded,
                          iconColor: const Color(0xFF059669),
                          title: 'Change Password',
                          subtitle: 'Update your account password',
                          onTap: () {
                            Navigator.pop(context);
                            AppNav.push(
                              context,
                              SmoothPageRoute(
                                page: const ChangePasswordScreen(),
                              ),
                            );
                          },
                        ),

                      const SizedBox(height: 16),

                      // Section 2: Support
                      _sectionHeader('SUPPORT & INFORMATION'),
                      const SizedBox(height: 6),
                      Builder(
                        builder: (context) {
                          final store = StoreSettingsRepository.instance.current;
                          final storeName = store.storeName.trim().isNotEmpty
                              ? store.storeName.trim()
                              : 'Store';
                          final supportPhone = store.supportPhone.trim();
                          final supportEmail = store.supportEmail.trim();
                          final address = store.address.trim();

                          return Column(
                            children: [
                              _menuItem(
                                icon: Icons.support_agent_rounded,
                                iconColor: const Color(0xFF0284C7),
                                title: '24x7 Customer Support',
                                subtitle: supportPhone.isNotEmpty
                                    ? 'Instant phone helpline: $supportPhone'
                                    : (supportEmail.isNotEmpty
                                        ? 'Support: $supportEmail'
                                        : 'Contact customer support'),
                                onTap: () async {
                                  if (supportPhone.isNotEmpty) {
                                    final cleanPhone = supportPhone
                                        .replaceAll(RegExp(r'[^\d+]'), '');
                                    final uri = Uri.parse('tel:$cleanPhone');
                                    if (await canLaunchUrl(uri)) {
                                      await launchUrl(uri);
                                      return;
                                    }
                                  }
                                  if (context.mounted) {
                                    AppSnackBar.info(
                                      context,
                                      supportPhone.isNotEmpty
                                          ? '📞 Helpline: $supportPhone'
                                          : '✉️ Support: $supportEmail',
                                    );
                                  }
                                },
                              ),
                              _menuItem(
                                icon: Icons.storefront_outlined,
                                iconColor: const Color(0xFF10B981),
                                title: 'Store Hub Information',
                                subtitle:
                                    address.isNotEmpty ? address : storeName,
                                onTap: () {
                                  AppDialog.alert(
                                    context,
                                    title: '$storeName Hub Location',
                                    message: [
                                      storeName,
                                      if (address.isNotEmpty) '📍 $address',
                                      if (supportPhone.isNotEmpty)
                                        '📞 Helpline: $supportPhone',
                                      if (supportEmail.isNotEmpty)
                                        '✉️ Email: $supportEmail',
                                    ].join('\n\n'),
                                    icon: Icons.storefront_rounded,
                                  );
                                },
                              ),
                              _menuItem(
                                icon: Icons.privacy_tip_outlined,
                                iconColor: const Color(0xFF64748B),
                                title: 'Privacy Policy & Terms',
                                subtitle: 'Safe, secure & transparent',
                                onTap: () {
                                  AppSnackBar.info(
                                    context,
                                    '$storeName Terms & Privacy Policy v1.0',
                                  );
                                },
                              ),
                            ],
                          );
                        },
                      ),

                      const SizedBox(height: 20),

                      // Login or Logout button depending on auth state
                      if (isLoggedIn)
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () async {
                              final confirmed =
                                  await AppDialog.logout(context);
                              if (confirmed == true && context.mounted) {
                                Navigator.pop(context);
                                context.read<AuthBloc>().add(LogoutEvent());
                                Navigator.pushAndRemoveUntil(
                                  context,
                                  FadeScalePageRoute(
                                    page: const LoginScreen(),
                                  ),
                                  (route) => false,
                                );
                              }
                            },
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(6),
                                border:
                                    Border.all(color: const Color(0xFFFEE2E2)),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.logout_rounded,
                                    color: Color(0xFFDC2626),
                                    size: 18,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Log Out',
                                    style: TextStyle(
                                      fontFamily: 'Manrope',
                                      color: Color(0xFFDC2626),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      else
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              Navigator.pop(context);
                              AppNav.push(
                                context,
                                SmoothPageRoute(page: const LoginScreen()),
                              );
                            },
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(6),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primary.withOpacity(0.25),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.login_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Log In / Sign Up',
                                    style: TextStyle(
                                      fontFamily: 'Manrope',
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                      const SizedBox(height: 16),

                      // Footer
                      const Center(
                        child: Column(
                          children: [
                            Text(
                              'Freshies Farms v1.0.0 (Build 2026)',
                              style: TextStyle(
                                fontFamily: 'Manrope',
                                color: Color(0xFF94A3B8),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Text(
        title,
        style: const TextStyle(
          fontFamily: 'Manrope',
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: Color(0xFF94A3B8),
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required Color color,
    required String title,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFF1F5F9)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1E293B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menuItem({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          onTap: onTap,
          dense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon, color: iconColor, size: 19),
          ),
          title: Text(
            title,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1E293B),
            ),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 11,
              color: Color(0xFF64748B),
            ),
          ),
          trailing: const Icon(
            Icons.arrow_forward_ios_rounded,
            size: 13,
            color: Color(0xFF94A3B8),
          ),
        ),
      ),
    );
  }
}
