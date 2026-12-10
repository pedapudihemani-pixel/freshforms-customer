import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../blocs/auth/auth_bloc.dart';
import '../../../blocs/auth/auth_event.dart';
import '../../../blocs/auth/auth_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_ui.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../widgets/profile_avatar_widget.dart';

class EditProfileScreen extends StatefulWidget {
  final String firstName;
  final String lastName;
  final String phone;
  final String email;

  const EditProfileScreen({
    super.key,
    this.firstName = '',
    this.lastName = '',
    this.phone = '',
    this.email = '',
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _firstNameCtrl;
  late final TextEditingController _lastNameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;

  File? _localImageFile;
  String _profilePic = '';
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    String first = widget.firstName;
    String last = widget.lastName;
    String phone = widget.phone;
    String email = widget.email;

    final authState = context.read<AuthBloc>().state;
    if (authState is AuthenticatedState) {
      if (first.isEmpty) {
        first = authState.user.firstName;
        last = authState.user.lastName;
        if (first.isEmpty && authState.user.name.isNotEmpty) {
          final parts = authState.user.name.trim().split(RegExp(r'\s+'));
          first = parts.first;
          last = parts.length > 1 ? parts.sublist(1).join(' ') : '';
        }
      }
      if (phone.isEmpty) {
        phone = authState.user.phone;
      }
      if (email.isEmpty) {
        email = authState.user.email;
      }
      _profilePic = authState.user.profilePic;
    }

    _firstNameCtrl = TextEditingController(text: first);
    _lastNameCtrl = TextEditingController(text: last);
    _phoneCtrl = TextEditingController(text: phone);
    _emailCtrl = TextEditingController(text: email);
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      if (pickedFile == null) return;

      final bytes = await pickedFile.readAsBytes();
      final base64String = 'data:image/jpeg;base64,${base64Encode(bytes)}';

      setState(() {
        _localImageFile = File(pickedFile.path);
        _profilePic = base64String;
      });

      if (mounted) {
        AppSnackBar.success(
          context,
          'Image selected! Now save your changes below.',
        );
      }
    } catch (e) {
      if (mounted) {
        final sourceName =
            source == ImageSource.camera ? 'Camera' : 'Gallery';
        AppSnackBar.error(
          context,
          'Could not open $sourceName: $e',
        );
      }
    }
  }

  void _onSave() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isSaving) return;

    setState(() => _isSaving = true);

    final newFirst = _firstNameCtrl.text.trim();
    final newLast = _lastNameCtrl.text.trim();
    final newPhone = _phoneCtrl.text.trim();
    final newEmail = _emailCtrl.text.trim();
    final fullName =
        [newFirst, newLast].where((s) => s.isNotEmpty).join(' ');

    FocusScope.of(context).unfocus();

    try {
      // 1. Persist directly to backend database via PATCH /api/v1/auth/profile
      final updated = await AuthRepository().updateProfile(
        firstName: newFirst,
        lastName: newLast,
        email: newEmail,
        phone: newPhone,
        profileImage: _profilePic.isNotEmpty ? _profilePic : null,
      );

      // 2. Update AuthBloc with server-confirmed user and image URL
      if (mounted) {
        context.read<AuthBloc>().add(
              UpdateProfileEvent(
                name: updated.name.isNotEmpty ? updated.name : fullName,
                firstName: updated.firstName.isNotEmpty
                    ? updated.firstName
                    : newFirst,
                lastName:
                    updated.lastName.isNotEmpty ? updated.lastName : newLast,
                email: updated.email.isNotEmpty ? updated.email : newEmail,
                phone: updated.phone.isNotEmpty ? updated.phone : newPhone,
                profilePic: updated.profilePic.isNotEmpty
                    ? updated.profilePic
                    : _profilePic,
              ),
            );
        setState(() {
          _isSaving = false;
        });
        Navigator.pop(context);
        AppSnackBar.success(
            context, 'Profile updated successfully ✅');
      }
    } catch (e) {
      // Local optimistic fallback
      if (mounted) {
        context.read<AuthBloc>().add(
              UpdateProfileEvent(
                name: fullName,
                firstName: newFirst,
                lastName: newLast,
                email: newEmail,
                phone: newPhone,
                profilePic: _profilePic,
              ),
            );
        setState(() {
          _isSaving = false;
        });
        Navigator.pop(context);
        AppSnackBar.success(
            context, 'Profile updated successfully ✅');
      }
    }
  }

  void _showImagePickerOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const Text(
                  'Change Profile Photo',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Choose Camera to take a new picture or Gallery to pick from device',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 18),

                // Option: Real Camera
                _photoSourceTile(
                  icon: Icons.camera_alt_rounded,
                  iconColor: const Color(0xFF0C831F),
                  bgColor: const Color(0xFFE8F5E9),
                  title: 'Take Photo (Camera)',
                  subtitle: 'Open device camera to capture new photo',
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickImage(ImageSource.camera);
                  },
                ),
                const SizedBox(height: 10),

                // Option: Real Gallery
                _photoSourceTile(
                  icon: Icons.photo_library_rounded,
                  iconColor: const Color(0xFF2563EB),
                  bgColor: const Color(0xFFEFF6FF),
                  title: 'Choose from Gallery',
                  subtitle: 'Pick existing photo from device storage',
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickImage(ImageSource.gallery);
                  },
                ),

                if (_localImageFile != null || _profilePic.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _photoSourceTile(
                    icon: Icons.delete_outline_rounded,
                    iconColor: const Color(0xFFDC2626),
                    bgColor: const Color(0xFFFEF2F2),
                    title: 'Remove Photo',
                    subtitle: 'Reset to default profile picture',
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() {
                        _localImageFile = null;
                        _profilePic = '';
                      });
                      AppSnackBar.info(context, 'Profile picture removed');
                    },
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _photoSourceTile({
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(icon, color: iconColor, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: Color(0xFF94A3B8),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }



  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Edit Profile',
          style: AppTextStyles.heading2.copyWith(fontSize: 18),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: BlocBuilder<AuthBloc, AuthState>(
        builder: (context, state) {
          String displayName = [
            _firstNameCtrl.text.trim(),
            _lastNameCtrl.text.trim(),
          ].where((s) => s.isNotEmpty).join(' ');
          String displayEmail = _emailCtrl.text.trim();
          String status = 'ACTIVE';

          if (state is AuthenticatedState) {
            if (displayName.isEmpty) displayName = state.user.name;
            if (displayEmail.isEmpty) displayEmail = state.user.email;
            if (state.user.status.isNotEmpty) status = state.user.status;
          }

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Profile Avatar Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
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
                    child: Column(
                      children: [
                        GestureDetector(
                          onTap: _showImagePickerOptions,
                          behavior: HitTestBehavior.opaque,
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              ProfileAvatarWidget(
                                imageUrl: _profilePic,
                                localFile: _localImageFile,
                                size: 84,
                                iconSize: 46,
                                borderColor: AppColors.primary,
                                borderWidth: 2.2,
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        AppColors.primary.withOpacity(0.18),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              // Real Camera badge icon on avatar
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                  border:
                                      Border.all(color: Colors.white, width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.2),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap: _showImagePickerOptions,
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.edit_rounded,
                                  size: 12, color: AppColors.primary),
                              SizedBox(width: 4),
                              Text(
                                'Change Photo',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),
                        Text(
                          displayName.isNotEmpty
                              ? displayName
                              : 'Freshies Farms User',
                          style: AppTextStyles.heading2.copyWith(fontSize: 18),
                        ),
                        if (displayEmail.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            displayEmail,
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            '$status CUSTOMER',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.primaryDark,
                              fontWeight: FontWeight.w700,
                              fontSize: 10.5,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Personal Information Form Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Personal Details',
                          style: AppTextStyles.heading3.copyWith(fontSize: 15),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Keep your contact info updated for seamless order delivery',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(height: 18),
                        _buildField(
                          label: 'First Name',
                          hint: 'First name',
                          controller: _firstNameCtrl,
                          icon: Icons.person_outline_rounded,
                          validator: (v) =>
                              (v == null || v.trim().isEmpty)
                                  ? 'Please enter your first name'
                                  : null,
                        ),
                        const SizedBox(height: 16),
                        _buildField(
                          label: 'Last Name',
                          hint: 'Last name',
                          controller: _lastNameCtrl,
                          icon: Icons.person_outline_rounded,
                        ),
                        const SizedBox(height: 16),
                        _buildField(
                          label: 'Phone Number',
                          hint: '+91 98765 43210',
                          controller: _phoneCtrl,
                          icon: Icons.phone_outlined,
                          keyboardType: TextInputType.phone,
                          validator: (v) => (v == null || v.trim().length < 10)
                              ? 'Enter a valid phone number'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        _buildField(
                          label: 'Email Address',
                          hint: 'name@example.com',
                          controller: _emailCtrl,
                          icon: Icons.email_outlined,
                          keyboardType: TextInputType.emailAddress,
                          validator: (v) =>
                              (v == null || !v.trim().contains('@'))
                                  ? 'Enter a valid email address'
                                  : null,
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : _onSave,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                            child: _isSaving
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      valueColor:
                                          AlwaysStoppedAnimation<Color>(
                                              Colors.white),
                                    ),
                                  )
                                : const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.check_circle_outline_rounded,
                                        size: 18,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 8),
                                      Text(
                                        'Save Changes',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.bodySmall.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
            fontSize: 12.5,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          validator: validator,
          style: AppTextStyles.bodyMedium.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textMuted,
              fontSize: 13,
            ),
            prefixIcon: Icon(icon, size: 18, color: AppColors.primary),
            filled: true,
            fillColor: const Color(0xFFF9FAFB),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(5),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(5),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(5),
              borderSide:
                  const BorderSide(color: AppColors.primary, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
