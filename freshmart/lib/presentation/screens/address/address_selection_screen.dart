import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../blocs/address/address_bloc.dart';
import '../../../blocs/address/address_event.dart';
import '../../../blocs/address/address_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_ui.dart';
import '../../../core/utils/page_transitions.dart';
import 'add_address_screen.dart';
import '../../../core/utils/app_navigation.dart';

class AddressSelectionScreen extends StatefulWidget {
  const AddressSelectionScreen({super.key});

  @override
  State<AddressSelectionScreen> createState() => _AddressSelectionScreenState();
}

class _AddressSelectionScreenState extends State<AddressSelectionScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AddressBloc>().add(LoadAddressesEvent());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Saved Addresses',
            style: AppTextStyles.heading2.copyWith(fontSize: 18)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: BlocConsumer<AddressBloc, AddressState>(
        listener: (context, state) {
          if (state is AddressLoaded && state.errorMessage != null) {
            AppSnackBar.error(context, state.errorMessage!);
          }
        },
        builder: (context, state) {
          if (state is AddressLoaded) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (state.addresses.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text(
                        'No saved addresses yet. Add your first delivery address below.',
                        style: AppTextStyles.bodySmall
                            .copyWith(color: AppColors.textMuted),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ...state.addresses.map((addr) {
                  final isSelected = state.selectedAddress?.id == addr.id;
                  IconData icon = Icons.location_on_outlined;
                  if (addr.title.toLowerCase().contains('home')) {
                    icon = Icons.home_outlined;
                  }
                  if (addr.title.toLowerCase().contains('work')) {
                    icon = Icons.work_outline;
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color:
                            isSelected ? AppColors.primary : AppColors.border,
                        width: isSelected ? 2 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          context
                              .read<AddressBloc>()
                              .add(SelectAddressEvent(addr.id));
                          Navigator.pop(context);
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppColors.primaryLight
                                      : const Color(0xFFF3F4F6),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  icon,
                                  color: isSelected
                                      ? AppColors.primary
                                      : AppColors.textSecondary,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(addr.title,
                                            style: AppTextStyles.heading3
                                                .copyWith(fontSize: 15)),
                                        if (addr.isDefault || isSelected) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: AppColors.primary,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              addr.isDefault
                                                  ? 'DEFAULT'
                                                  : 'SELECTED',
                                              style: AppTextStyles.bodySmall
                                                  .copyWith(
                                                color: Colors.white,
                                                fontSize: 9,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      addr.recipientName,
                                      style: AppTextStyles.bodyMedium.copyWith(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13),
                                    ),
                                    Text(
                                      addr.fullAddress,
                                      style: AppTextStyles.bodySmall.copyWith(
                                          color: AppColors.textSecondary,
                                          fontSize: 12),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Phone: ${addr.phone}',
                                      style: AppTextStyles.bodySmall.copyWith(
                                          color: AppColors.textMuted,
                                          fontSize: 11),
                                    ),
                                    if (addr.isSaved) ...[
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          InkWell(
                                            onTap: () {
                                              AppNav.push(
                                                context,
                                                SmoothPageRoute(
                                                  page: AddAddressScreen(
                                                      existingAddress: addr),
                                                ),
                                              );
                                            },
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 4,
                                                      vertical: 2),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                      Icons.edit_outlined,
                                                      size: 14,
                                                      color: AppColors.primary),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'Edit',
                                                    style: AppTextStyles
                                                        .bodySmall
                                                        .copyWith(
                                                      color: AppColors.primary,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 11.5,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 14),
                                          InkWell(
                                            onTap: () async {
                                              final confirmed =
                                                  await AppDialog.confirm(
                                                context,
                                                title: 'Delete Address?',
                                                message:
                                                    'Remove "${addr.title}" from your saved addresses?',
                                                confirmLabel: 'Delete',
                                                cancelLabel: 'Cancel',
                                                isDestructive: true,
                                                icon: Icons
                                                    .delete_outline_rounded,
                                              );
                                              if (confirmed == true &&
                                                  context.mounted) {
                                                context.read<AddressBloc>().add(
                                                    DeleteAddressEvent(
                                                        addr.id));
                                              }
                                            },
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 4,
                                                      vertical: 2),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                      Icons
                                                          .delete_outline_rounded,
                                                      size: 14,
                                                      color: AppColors.error),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'Delete',
                                                    style: AppTextStyles
                                                        .bodySmall
                                                        .copyWith(
                                                      color: AppColors.error,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 11.5,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Radio<String>(
                                value: addr.id,
                                groupValue: state.selectedAddress?.id,
                                activeColor: AppColors.primary,
                                onChanged: (val) {
                                  if (val != null) {
                                    context
                                        .read<AddressBloc>()
                                        .add(SelectAddressEvent(val));
                                    Navigator.pop(context);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    AppNav.push(
                      context,
                      SmoothPageRoute(page: const AddAddressScreen()),
                    );
                  },
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text('Add New Address'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ],
            );
          }
          return const Center(child: CircularProgressIndicator());
        },
      ),
    );
  }
}
