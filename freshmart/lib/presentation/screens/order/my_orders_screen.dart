import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../blocs/cart/cart_bloc.dart';
import '../../../blocs/cart/cart_event.dart';
import '../../../blocs/order/order_bloc.dart';
import '../../../blocs/order/order_event.dart';
import '../../../blocs/order/order_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_ui.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/page_transitions.dart';
import '../../../data/models/order_model.dart';
import '../cart/cart_screen.dart';
import 'track_order_screen.dart';
import '../../../core/utils/app_navigation.dart';

class MyOrdersScreen extends StatefulWidget {
  final bool isRootTab;

  const MyOrdersScreen({
    super.key,
    this.isRootTab = false,
  });

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

enum _OrderFilter { all, active, placed, outForDelivery, delivered, cancelled }

extension on _OrderFilter {
  String get label {
    switch (this) {
      case _OrderFilter.all:
        return 'All';
      case _OrderFilter.active:
        return 'Active';
      case _OrderFilter.placed:
        return 'Order Placed';
      case _OrderFilter.outForDelivery:
        return 'Out for Delivery';
      case _OrderFilter.delivered:
        return 'Delivered';
      case _OrderFilter.cancelled:
        return 'Cancelled';
    }
  }

  bool matches(OrderModel o) {
    switch (this) {
      case _OrderFilter.all:
        return true;
      case _OrderFilter.active:
        return o.status != OrderStatus.delivered &&
            o.status != OrderStatus.cancelled;
      case _OrderFilter.placed:
        // Received by the store but not yet dispatched.
        return o.status == OrderStatus.placed ||
            o.status == OrderStatus.confirmed ||
            o.status == OrderStatus.preparing;
      case _OrderFilter.outForDelivery:
        return o.status == OrderStatus.outForDelivery;
      case _OrderFilter.delivered:
        return o.status == OrderStatus.delivered;
      case _OrderFilter.cancelled:
        return o.status == OrderStatus.cancelled;
    }
  }
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  _OrderFilter _selectedFilter = _OrderFilter.all;

  @override
  void initState() {
    super.initState();
    context.read<OrderBloc>().add(LoadOrdersEvent());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('My Orders', style: AppTextStyles.heading2.copyWith(fontSize: 18)),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: widget.isRootTab
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
      ),
      body: BlocBuilder<OrderBloc, OrderState>(
        builder: (context, state) {
          final allOrders =
              state is OrdersLoaded ? state.orders : const <OrderModel>[];
          return Column(
            children: [
              // Filter chips (horizontally scrollable, with counts)
              Container(
                color: Colors.white,
                height: 54,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  itemCount: _OrderFilter.values.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final f = _OrderFilter.values[i];
                    final count = allOrders.where(f.matches).length;
                    return _buildFilterChip(f, count);
                  },
                ),
              ),

              // Orders List
              Expanded(
                child: Builder(
                  builder: (context) {
                    if (state is OrderInitial) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (state is! OrdersLoaded) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final orders =
                        allOrders.where(_selectedFilter.matches).toList();

                    if (orders.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.receipt_long_rounded,
                                  size: 48, color: AppColors.primary),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _selectedFilter == _OrderFilter.all
                                  ? 'No Orders Found'
                                  : 'No ${_selectedFilter.label} Orders',
                              style: AppTextStyles.heading2.copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 32),
                              child: Text(
                                _selectedFilter == _OrderFilter.all
                                    ? 'Discover fresh products and get them delivered to your doorstep!'
                                    : 'Orders with this status will appear here.',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.bodyMedium.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.all(16),
                      physics: const BouncingScrollPhysics(),
                      itemCount: orders.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 14),
                      itemBuilder: (context, index) {
                        final order = orders[index];
                        return _buildOrderCard(order);
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFilterChip(_OrderFilter filter, int count) {
    final isSelected = _selectedFilter == filter;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = filter),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: isSelected ? AppColors.primary : const Color(0xFFE5E7EB),
            width: 1,
          ),
        ),
        child: Text(
          count > 0 ? '${filter.label} ($count)' : filter.label,
          textAlign: TextAlign.center,
          style: AppTextStyles.bodySmall.copyWith(
            color: isSelected ? Colors.white : AppColors.textPrimary,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildOrderCard(OrderModel order) {
    final isDelivered = order.status == OrderStatus.delivered;
    final isCancelled = order.status == OrderStatus.cancelled;

    Color badgeBg = AppColors.accentYellowLight;
    Color badgeText = const Color(0xFFB78103);
    if (isDelivered) {
      badgeBg = AppColors.primaryLight;
      badgeText = AppColors.primaryDark;
    } else if (isCancelled) {
      badgeBg = const Color(0xFFFFEBEE);
      badgeText = AppColors.error;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Order Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('#${order.id}', style: AppTextStyles.heading3.copyWith(fontSize: 14)),
                  Text(
                    DateFormat('dd MMM yyyy, hh:mm a').format(order.createdAt),
                    style: AppTextStyles.bodySmall.copyWith(color: AppColors.textMuted, fontSize: 11),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (order.hasCancelledItems) ...[
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFFCA5A5)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.remove_circle_outline,
                              size: 10, color: Color(0xFFDC2626)),
                          SizedBox(width: 3),
                          Text(
                            'Item Cancelled',
                            style: TextStyle(
                              color: Color(0xFFDC2626),
                              fontWeight: FontWeight.w800,
                              fontSize: 9.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      order.status.displayName,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: badgeText,
                        fontWeight: FontWeight.w800,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.divider),
          const SizedBox(height: 12),

          // Items Thumbnails Row
          Row(
            children: [
              // Thumbnails
              Row(
                children: (order.hasCancelledItems && order.activeItems.isNotEmpty
                        ? order.activeItems
                        : order.items)
                    .take(3)
                    .map((item) {
                  return Container(
                    margin: const EdgeInsets.only(right: 6),
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: item.product.imageUrl.trim().isNotEmpty
                          ? Image.network(
                              item.product.imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  const Icon(Icons.eco,
                                      color: AppColors.primary, size: 20),
                            )
                          : const Icon(Icons.eco,
                              color: AppColors.primary, size: 20),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  order.hasCancelledItems
                      ? '${order.activeItems.map((i) => '${i.quantity}x ${i.product.name}').join(', ')}${order.cancelledItemsCount > 0 ? ' • (${order.cancelledItemsCount} cancelled)' : ''}'
                      : order.items.map((i) => '${i.quantity}x ${i.product.name}').join(', '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodySmall.copyWith(
                      fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Footer Row: Total & Action CTA Buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    order.hasCancelledItems
                        ? (order.paymentMethod.toUpperCase().contains('COD') ||
                                order.paymentMethod.toUpperCase().contains('CASH')
                            ? 'Payable Total'
                            : 'Updated Total')
                        : 'Total Paid',
                    style: AppTextStyles.bodySmall
                        .copyWith(fontSize: 10, color: AppColors.textMuted),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (order.hasCancelledItems &&
                          order.originalTotalAmount > order.total) ...[
                        Text(
                          CurrencyFormatter.format(order.originalTotalAmount),
                          style: AppTextStyles.bodySmall.copyWith(
                            fontSize: 11,
                            decoration: TextDecoration.lineThrough,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        CurrencyFormatter.format(order.total),
                        style: AppTextStyles.heading3.copyWith(
                          fontSize: 15,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                children: [
                  // Track Order Button
                  ElevatedButton(
                    onPressed: () {
                      AppNav.push(
                        context,
                        SmoothPageRoute(
                          page: TrackOrderScreen(order: order),
                          dedupeKey: order.apiId,
                        ),
                      ).then((_) {
                        if (mounted) {
                          context.read<OrderBloc>().add(LoadOrdersEvent());
                        }
                      });
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                      elevation: 0,
                    ),
                    child: Text('Track Order', style: AppTextStyles.button.copyWith(fontSize: 12, color: Colors.white)),
                  ),
                  const SizedBox(width: 8),

                  // Reorder Button
                  OutlinedButton(
                    onPressed: () {
                      final itemsToReorder =
                          order.hasCancelledItems && order.activeItems.isNotEmpty
                              ? order.activeItems
                              : order.items;
                      for (var item in itemsToReorder) {
                        context.read<CartBloc>().add(AddToCartEvent(item.product, quantity: item.quantity));
                      }
                      AppNav.push(
                        context,
                        SmoothPageRoute(page: const CartScreen()),
                      );
                      ScaffoldMessenger.of(context).removeCurrentSnackBar();
                      AppSnackBar.success(context, 'Items added to cart! 🛒');
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                    ),
                    child: Text('Reorder', style: AppTextStyles.button.copyWith(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
