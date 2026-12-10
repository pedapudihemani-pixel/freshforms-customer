import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../blocs/address/address_bloc.dart';
import '../../../blocs/address/address_state.dart';
import '../../../blocs/auth/auth_bloc.dart';
import '../../../blocs/auth/auth_event.dart';
import '../../../blocs/auth/auth_state.dart';
import '../../../blocs/order/order_bloc.dart';
import '../../../blocs/order/order_state.dart';
import '../../../blocs/product/product_bloc.dart';
import '../../../blocs/product/product_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_ui.dart';
import '../../../core/utils/page_transitions.dart';
import '../../../data/repositories/store_settings_repository.dart';
import '../../widgets/auth/change_password_sheet.dart';
import '../../widgets/auth/login_prompt_sheet.dart';
import '../../widgets/profile_avatar_widget.dart';
import '../address/address_selection_screen.dart';
import '../auth/login_screen.dart';
import '../order/my_orders_screen.dart';
import 'coupons_offers_screen.dart';
import 'edit_profile_screen.dart';
import 'wishlist_screen.dart';
import '../../../core/utils/app_navigation.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    final authState = context.read<AuthBloc>().state;
    if (authState is AuthenticatedState) {
      context.read<AuthBloc>().add(LoadProfileEvent());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'My Account',
          style: AppTextStyles.heading2.copyWith(fontSize: 18),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
      ),
      body: BlocBuilder<AuthBloc, AuthState>(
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

          void handleHeaderTap() {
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
          }

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
            child: Column(
              children: [
                // User / Guest Info Card
                GestureDetector(
                  onTap: handleHeaderTap,
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.03),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        ProfileAvatarWidget(
                          imageUrl:
                              isLoggedIn ? authState.user.profilePic : null,
                          size: 60,
                          iconSize: 34,
                          borderColor: AppColors.primary,
                          borderWidth: 2,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                displayHeading,
                                style: AppTextStyles.heading2.copyWith(
                                  fontSize: 17,
                                ),
                              ),
                              const SizedBox(height: 3),
                              if (isLoggedIn) ...[
                                if (phone.isNotEmpty)
                                  Text(
                                    phone,
                                    style: AppTextStyles.bodyMedium.copyWith(
                                      color: AppColors.textSecondary,
                                      fontSize: 13,
                                    ),
                                  ),
                                if (email.isNotEmpty)
                                  Text(
                                    email,
                                    style: AppTextStyles.bodySmall.copyWith(
                                      color: AppColors.textMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                              ] else
                                Text(
                                  'Sign in to manage orders, addresses & exclusive offers',
                                  style: AppTextStyles.bodySmall.copyWith(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (isLoggedIn)
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.edit_rounded,
                              size: 18,
                              color: AppColors.primary,
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Login',
                              style: AppTextStyles.button.copyWith(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                if (isLoggedIn && authState.user.isBusiness) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.08),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'B2B WHOLESALE ACCOUNT',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            const Spacer(),
                            const Icon(
                              Icons.verified_rounded,
                              size: 16,
                              color: Color(0xFF86EFAC),
                            ),
                            const SizedBox(width: 4),
                            const Text(
                              'Verified Partner',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF86EFAC),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          authState.user.businessName.isNotEmpty
                              ? authState.user.businessName
                              : 'Registered Business Partner',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        if (authState.user.businessCategory.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            authState.user.businessCategory,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                        if (authState.user.gstNumber.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'GSTIN: ${authState.user.gstNumber}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontFamily: 'monospace',
                                color: Color(0xFFCBD5E1),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: AppColors.primary.withOpacity(0.3)),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.local_shipping_rounded,
                                size: 14,
                                color: Color(0xFF86EFAC),
                              ),
                              SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Bulk B2B orders routed directly to wholesale dispatch.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFFE2E8F0),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 16),

                // Quick Stats Row
                Row(
                  children: [
                    Expanded(
                      child: BlocBuilder<OrderBloc, OrderState>(
                        builder: (context, state) {
                          int count = 0;
                          if (state is OrdersLoaded) count = state.orders.length;
                          return _buildStatCard(
                            icon: Icons.receipt_long_rounded,
                            color: AppColors.primary,
                            title: '$count Orders',
                            subtitle: 'Past & Active',
                            onTap: () {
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
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BlocBuilder<ProductBloc, ProductState>(
                        builder: (context, state) {
                          int count = 0;
                          if (state is ProductLoaded) {
                            count = state.wishlistedIds.length;
                          }
                          return _buildStatCard(
                            icon: Icons.favorite_rounded,
                            color: AppColors.error,
                            title: '$count Items',
                            subtitle: 'In Wishlist',
                            onTap: () {
                              AppNav.push(
                                context,
                                SmoothPageRoute(page: const WishlistScreen()),
                              );
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BlocBuilder<AddressBloc, AddressState>(
                        builder: (context, state) {
                          int count = 0;
                          if (state is AddressLoaded) {
                            count = state.addresses.length;
                          }
                          return _buildStatCard(
                            icon: Icons.location_on_rounded,
                            color: AppColors.accentOrange,
                            title: '$count Saved',
                            subtitle: 'Addresses',
                            onTap: () {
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

                // Menu Group 1: Shopping & Activity
                _buildMenuGroup([
                  if (isLoggedIn)
                    _buildMenuItem(
                      icon: Icons.person_outline_rounded,
                      title: 'Edit Profile',
                      subtitle: 'Update your name, phone & email details',
                      onTap: handleHeaderTap,
                    ),
                  _buildMenuItem(
                    icon: Icons.receipt_long_outlined,
                    title: 'My Orders',
                    subtitle: 'Active, delivered & cancelled orders',
                    onTap: () {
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
                  _buildMenuItem(
                    icon: Icons.favorite_border_rounded,
                    title: 'Wishlist ❤️',
                    subtitle: 'Your saved favorite grocery items',
                    onTap: () {
                      AppNav.push(
                        context,
                        SmoothPageRoute(page: const WishlistScreen()),
                      );
                    },
                  ),
                  _buildMenuItem(
                    icon: Icons.location_on_outlined,
                    title: 'Delivery Addresses',
                    subtitle: 'Manage home, office & other locations',
                    onTap: () {
                      AppNav.push(
                        context,
                        SmoothPageRoute(page: const AddressSelectionScreen()),
                      );
                    },
                  ),
                  _buildMenuItem(
                    icon: Icons.local_offer_outlined,
                    title: 'Coupons & Offers',
                    subtitle: 'Avail offers & promo codes',
                    onTap: () {
                      AppNav.push(
                        context,
                        SmoothPageRoute(page: const CouponsOffersScreen()),
                      );
                    },
                  ),
                  if (isLoggedIn)
                    _buildMenuItem(
                      icon: Icons.lock_outline_rounded,
                      title: 'Change Password',
                      subtitle: 'Update your account password securely',
                      onTap: () {
                        AppNav.push(
                          context,
                          SmoothPageRoute(page: const ChangePasswordScreen()),
                        );
                      },
                    ),
                ]),

                const SizedBox(height: 14),

                // Menu Group 2: Support & Company
                Builder(
                  builder: (context) {
                    final store = StoreSettingsRepository.instance.current;
                    final storeName = store.storeName.trim().isNotEmpty
                        ? store.storeName.trim()
                        : 'Store';
                    final supportPhone = store.supportPhone.trim();
                    final supportEmail = store.supportEmail.trim();
                    final address = store.address.trim();

                    return _buildMenuGroup([
                      _buildMenuItem(
                        icon: Icons.headset_mic_outlined,
                        title: 'Help & 24x7 Support',
                        subtitle: supportPhone.isNotEmpty
                            ? 'Direct customer service helpline: $supportPhone'
                            : (supportEmail.isNotEmpty
                                ? 'Customer support: $supportEmail'
                                : 'Contact customer support'),
                        onTap: () async {
                          if (supportPhone.isNotEmpty) {
                            final cleanPhone =
                                supportPhone.replaceAll(RegExp(r'[^\d+]'), '');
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
                                  ? '📞 $storeName Support: $supportPhone'
                                  : '✉️ $storeName Support: $supportEmail',
                            );
                          }
                        },
                      ),
                      _buildMenuItem(
                        icon: Icons.storefront_outlined,
                        title: 'Store Hub Information',
                        subtitle: address.isNotEmpty ? address : storeName,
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
                      _buildMenuItem(
                        icon: Icons.shield_outlined,
                        title: 'Terms of Service & Privacy Policy',
                        subtitle: '100% data protection & transparent policy',
                        onTap: () {
                          AppSnackBar.info(
                            context,
                            '$storeName Terms & Privacy Policy v1.0',
                          );
                        },
                      ),
                    ]);
                  },
                ),

                const SizedBox(height: 20),

                // Login or Logout Button
                if (isLoggedIn)
                  GestureDetector(
                    onTap: () async {
                      final confirmed = await AppDialog.logout(context);
                      if (confirmed == true && context.mounted) {
                        context.read<AuthBloc>().add(LogoutEvent());
                        Navigator.pushAndRemoveUntil(
                          context,
                          FadeScalePageRoute(page: const LoginScreen()),
                          (route) => false,
                        );
                      }
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFFCA5A5)),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.logout_rounded,
                            color: Color(0xFFDC2626),
                            size: 20,
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Log Out',
                            style: TextStyle(
                              color: Color(0xFFDC2626),
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'Manrope',
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  GestureDetector(
                    onTap: () {
                      AppNav.push(
                        context,
                        SmoothPageRoute(page: const LoginScreen()),
                      );
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.login_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Log In / Sign Up',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              fontFamily: 'Manrope',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 24),
                // App Version
                Text(
                  'Freshies Farms v1.0.0 (Build 2026)',
                  style: AppTextStyles.bodySmall
                      .copyWith(color: AppColors.textMuted, fontSize: 11),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(title, style: AppTextStyles.heading3.copyWith(fontSize: 13)),
            Text(
              subtitle,
              style: AppTextStyles.bodySmall
                  .copyWith(color: AppColors.textMuted, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuGroup(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: children,
      ),
    );
  }

  Widget _buildMenuItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: AppColors.textPrimary, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.heading3.copyWith(fontSize: 13.5),
                  ),
                  Text(
                    subtitle,
                    style: AppTextStyles.bodySmall
                        .copyWith(color: AppColors.textMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              color: AppColors.textMuted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
