import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../services/google_drive_service.dart';

class ManageFacultyPage extends StatefulWidget {
  const ManageFacultyPage({super.key});

  @override
  State<ManageFacultyPage> createState() => _ManageFacultyPageState();
}

class _ManageFacultyPageState extends State<ManageFacultyPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final ImagePicker _picker = ImagePicker();
  final GoogleDriveService _driveService = GoogleDriveService();

  Future<File?> _pickImage() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    if (image == null) return null;
    return File(image.path);
  }

  Future<String?> _uploadStaffImage(File imageFile) async {
    String? fileId = await _driveService.uploadImage(imageFile);
    if (fileId != null) {
      return "https://drive.google.com/uc?export=view&id=$fileId";
    }
    return null;
  }

  void _showFacultyForm([DocumentSnapshot? doc]) async {
    final bool isEditing = doc != null;
    final Map<String, dynamic>? data = doc?.data() as Map<String, dynamic>?;

    String oldName = data?['fullName'] ?? "";
    final nameController = TextEditingController(text: oldName);
    final designationController = TextEditingController(text: data?['designation'] ?? "");
    final departmentController = TextEditingController(text: data?['department'] ?? "");
    final joiningDateController = TextEditingController(text: data?['joiningDate'] ?? "");
    final educationController = TextEditingController(text: data?['education'] ?? "");
    final specializationController = TextEditingController(text: data?['specialization'] ?? "");
    final interestController = TextEditingController(text: data?['interest'] ?? "");
    final emailController = TextEditingController(text: data?['email'] ?? "");
    
    String? currentPhotoUrl = data?['photoUrl'];
    File? selectedImage;
    bool isUploading = false;

    final subjectsSnapshot = await _firestore.collection('subjects').get();
    final allSubjects = subjectsSnapshot.docs.map((doc) => doc['name'] as String).toList();
    List<String> selectedSubjects = List<String>.from(data?['teachableSubjects'] ?? []);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
            top: 20,
            left: 20,
            right: 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isEditing ? "Edit Faculty" : "Add New Faculty",
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                  ],
                ),
                const SizedBox(height: 20),
                Center(
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 50,
                        backgroundColor: Colors.grey[200],
                        backgroundImage: selectedImage != null 
                          ? FileImage(selectedImage!) 
                          : (currentPhotoUrl != null ? NetworkImage(currentPhotoUrl!) : null) as ImageProvider?,
                        child: (selectedImage == null && currentPhotoUrl == null) 
                          ? const Icon(Icons.person, size: 50, color: Colors.grey) 
                          : null,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: CircleAvatar(
                          backgroundColor: Theme.of(context).colorScheme.primary,
                          radius: 18,
                          child: IconButton(
                            icon: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
                            onPressed: () async {
                              final img = await _pickImage();
                              if (img != null) {
                                setDialogState(() => selectedImage = img);
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _buildFormTextField(nameController, "Name", Icons.person_outline),
                _buildFormTextField(designationController, "Designation", Icons.work_outline),
                _buildFormTextField(departmentController, "Department", Icons.business_outlined),
                _buildFormTextField(joiningDateController, "Date of Joining", Icons.calendar_today_outlined),
                _buildFormTextField(educationController, "Education", Icons.school_outlined, maxLines: 2),
                _buildFormTextField(specializationController, "Branch / Specialization", Icons.psychology_outlined),
                _buildFormTextField(interestController, "Areas of Interest", Icons.star_border, maxLines: 2),
                _buildFormTextField(emailController, "Email", Icons.email_outlined),
                const SizedBox(height: 20),
                const Text("Teachable Subjects", style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8.0,
                  runSpacing: 4.0,
                  children: allSubjects.map((subject) {
                    return FilterChip(
                      label: Text(subject, style: const TextStyle(fontSize: 12)),
                      selected: selectedSubjects.contains(subject),
                      onSelected: (bool selected) {
                        setDialogState(() {
                          if (selected) {
                            selectedSubjects.add(subject);
                          } else {
                            selectedSubjects.remove(subject);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                    ),
                    onPressed: isUploading ? null : () async {
                      setDialogState(() => isUploading = true);
                      
                      String? finalPhotoUrl = currentPhotoUrl;
                      
                      if (selectedImage != null) {
                        finalPhotoUrl = await _uploadStaffImage(selectedImage!);
                      }

                      Map<String, dynamic> facultyData = {
                        'fullName': nameController.text.trim(),
                        'designation': designationController.text.trim(),
                        'department': departmentController.text.trim(),
                        'joiningDate': joiningDateController.text.trim(),
                        'education': educationController.text.trim(),
                        'specialization': specializationController.text.trim(),
                        'interest': interestController.text.trim(),
                        'email': emailController.text.trim(),
                        'role': 'Faculty',
                        'teachableSubjects': selectedSubjects,
                        'photoUrl': finalPhotoUrl,
                      };

                      if (isEditing) {
                        await _firestore.collection('users').doc(doc.id).update(facultyData);
                        if (oldName.isNotEmpty && oldName != nameController.text.trim()) {
                          await _cascadeFacultyNameUpdate(oldName, nameController.text.trim());
                        }
                      } else {
                        await _firestore.collection('users').add(facultyData);
                      }
                      
                      if (mounted) Navigator.pop(context);
                    },
                    child: isUploading 
                      ? const CircularProgressIndicator(color: Colors.white) 
                      : Text(isEditing ? "UPDATE FACULTY" : "ADD FACULTY"),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _cascadeFacultyNameUpdate(String oldName, String newName) async {
    try {
      final ttDoc = await _firestore.collection('timetables').doc('current').get();
      if (!ttDoc.exists) return;

      Map<String, dynamic> data = ttDoc.data() as Map<String, dynamic>;
      Map<String, dynamic> schedule = data['schedule'] as Map<String, dynamic>;
      bool changed = false;

      schedule.forEach((className, days) {
        (days as Map<String, dynamic>).forEach((day, slots) {
          List<dynamic> slotList = slots as List<dynamic>;
          for (int i = 0; i < slotList.length; i++) {
            var cell = slotList[i];
            if (cell == null) continue;

            if (cell['type'] == 'Practical') {
              List<dynamic> batches = cell['batches'] ?? [];
              for (var batch in batches) {
                if (batch['fac'] == oldName) {
                  batch['fac'] = newName;
                  changed = true;
                }
              }
            } else if (cell['fac'] == oldName) {
              cell['fac'] = newName;
              changed = true;
            }
          }
        });
      });

      if (changed) {
        await _firestore.collection('timetables').doc('current').update({'schedule': schedule});
      }
    } catch (e) {
      debugPrint("Error cascading faculty name update: $e");
    }
  }

  void _deleteFaculty(String id) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Delete Faculty"),
        content: const Text("Are you sure you want to remove this faculty?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
          TextButton(
            onPressed: () async {
              await _firestore.collection('users').doc(id).delete();
              if (mounted) Navigator.pop(context);
            },
            child: const Text("DELETE", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Widget _buildFormTextField(TextEditingController controller, String label, IconData icon, {int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Manage Faculty"),
        centerTitle: true,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _firestore.collection('users').where('role', isEqualTo: 'Faculty').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            debugPrint("ManageFacultyPage Error: ${snapshot.error}");
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Text(
                  "Error: ${snapshot.error}. Please check your Firestore rules.",
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;

          if (docs.isEmpty) {
            return const Center(child: Text("No faculty members found. Click the + button to add one."));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(15),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data() as Map<String, dynamic>;
              final teachableSubjects = List<String>.from(data['teachableSubjects'] ?? []);
              final photoUrl = data['photoUrl'];

              return Card(
                margin: const EdgeInsets.only(bottom: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(context).colorScheme.primary.withOpacity(0.1),
                    backgroundImage: photoUrl != null ? NetworkImage(photoUrl) : null,
                    child: photoUrl == null ? Text(data['fullName']?[0] ?? "F") : null,
                  ),
                  title: Text(data['fullName'] ?? "No Name", style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("${data['designation'] ?? 'N/A'} - ${data['department'] ?? 'N/A'}"),
                      if (teachableSubjects.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text("Teaches: ${teachableSubjects.join(', ')}", style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic)),
                      ]
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.blue),
                        onPressed: () => _showFacultyForm(doc),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () => _deleteFaculty(doc.id),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showFacultyForm(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
