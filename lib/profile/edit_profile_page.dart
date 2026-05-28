import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../services/google_drive_service.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController designationController = TextEditingController();
  final TextEditingController departmentController = TextEditingController();
  final TextEditingController joiningDateController = TextEditingController();
  final TextEditingController educationController = TextEditingController();
  final TextEditingController specializationController = TextEditingController();
  final TextEditingController interestController = TextEditingController();
  final TextEditingController emailController = TextEditingController();

  bool isLoading = true;
  String? currentPhotoUrl;
  File? selectedImage;
  final User? user = FirebaseAuth.instance.currentUser;
  final ImagePicker _picker = ImagePicker();
  final GoogleDriveService _driveService = GoogleDriveService();

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    if (user != null) {
      try {
        DocumentSnapshot doc = await FirebaseFirestore.instance.collection('users').doc(user!.uid).get();
        if (doc.exists) {
          Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
          setState(() {
            nameController.text = data['fullName'] ?? "";
            designationController.text = data['designation'] ?? "";
            departmentController.text = data['department'] ?? "";
            joiningDateController.text = data['joiningDate'] ?? "";
            educationController.text = data['education'] ?? "";
            specializationController.text = data['specialization'] ?? "";
            interestController.text = data['interest'] ?? "";
            emailController.text = data['email'] ?? user!.email ?? "";
            currentPhotoUrl = data['photoUrl'];
          });
        } else {
          setState(() {
            nameController.text = user!.displayName ?? "";
            emailController.text = user!.email ?? "";
            currentPhotoUrl = user!.photoURL;
          });
        }
      } catch (e) {
        debugPrint("Error loading profile: $e");
      } finally {
        setState(() => isLoading = false);
      }
    }
  }

  Future<void> _pickImage() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      final File imageFile = File(image.path);
      final int sizeInBytes = await imageFile.length();
      final double sizeInMb = sizeInBytes / (1024 * 1024);

      if (sizeInMb < 1 || sizeInMb > 5) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Image size must be between 1 MB and 5 MB. Current size: ${sizeInMb.toStringAsFixed(2)} MB"),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      setState(() => selectedImage = imageFile);
    }
  }

  Future<void> _saveProfile() async {
    if (user == null) return;

    setState(() => isLoading = true);
    try {
      String? finalPhotoUrl = currentPhotoUrl;
      
      if (selectedImage != null) {
        // Upload new photo and delete old one from Drive
        String? fileId = await _driveService.uploadImage(selectedImage!, oldFileUrl: currentPhotoUrl);
        if (fileId != null) {
          finalPhotoUrl = "https://drive.google.com/uc?export=view&id=$fileId";
        }
      }

      await FirebaseFirestore.instance.collection('users').doc(user!.uid).update({
        'fullName': nameController.text.trim(),
        'designation': designationController.text.trim(),
        'department': departmentController.text.trim(),
        'joiningDate': joiningDateController.text.trim(),
        'education': educationController.text.trim(),
        'specialization': specializationController.text.trim(),
        'interest': interestController.text.trim(),
        'email': emailController.text.trim(),
        'photoUrl': finalPhotoUrl,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Profile Updated Successfully"), backgroundColor: Colors.green),
        );
        Navigator.pop(context, true); // Pass true to indicate update
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error updating profile: $e"), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text("Edit Profile", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
      ),
      body: isLoading 
        ? const Center(child: CircularProgressIndicator())
        : SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 20),
            child: Column(
              children: [
                Center(
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _pickImage,
                        child: Stack(
                          children: [
                            CircleAvatar(
                              radius: 60,
                              backgroundColor: Colors.grey[200],
                              backgroundImage: selectedImage != null 
                                ? FileImage(selectedImage!) 
                                : (currentPhotoUrl != null ? NetworkImage(currentPhotoUrl!) : null) as ImageProvider?,
                              child: (selectedImage == null && currentPhotoUrl == null)
                                ? Icon(Icons.person, size: 80, color: primaryColor.withOpacity(0.5))
                                : null,
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: CircleAvatar(
                                radius: 18,
                                backgroundColor: primaryColor,
                                child: const Icon(Icons.camera_alt, color: Colors.white, size: 18),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 15),
                      Text(
                        nameController.text.isEmpty ? "Faculty Name" : nameController.text,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        emailController.text,
                        style: TextStyle(color: Colors.grey[600], fontSize: 14),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),

                _buildTextField(controller: nameController, label: "Name", icon: Icons.person_outline, primaryColor: primaryColor),
                const SizedBox(height: 15),
                _buildTextField(controller: designationController, label: "Designation", icon: Icons.work_outline, primaryColor: primaryColor),
                const SizedBox(height: 15),
                _buildTextField(controller: departmentController, label: "Department", icon: Icons.account_balance_outlined, primaryColor: primaryColor),
                const SizedBox(height: 15),
                _buildTextField(controller: joiningDateController, label: "Date of Joining", icon: Icons.calendar_today_outlined, primaryColor: primaryColor),
                const SizedBox(height: 15),
                _buildTextField(controller: educationController, label: "Education", icon: Icons.school_outlined, primaryColor: primaryColor, maxLines: 2),
                const SizedBox(height: 15),
                _buildTextField(controller: specializationController, label: "Branch / Specialization", icon: Icons.psychology_outlined, primaryColor: primaryColor),
                const SizedBox(height: 15),
                _buildTextField(controller: interestController, label: "Areas of Interest", icon: Icons.star_border, primaryColor: primaryColor, maxLines: 2),
                const SizedBox(height: 15),
                _buildTextField(controller: emailController, label: "Email", icon: Icons.email_outlined, primaryColor: primaryColor, enabled: false),
                const SizedBox(height: 30),

                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                        ),
                        child: const Text("CANCEL"),
                      ),
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _saveProfile,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text("SAVE CHANGES"),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required Color primaryColor,
    int maxLines = 1,
    bool enabled = true,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      enabled: enabled,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: primaryColor),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: primaryColor.withOpacity(0.3)),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: Colors.grey),
        ),
      ),
    );
  }
}
