import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../login/login_page.dart';
import 'manage_faculty_page.dart';
import 'manage_classes_page.dart';
import 'manage_subjects_page.dart';
import 'manage_rooms_page.dart';
import 'generate_timetable_page.dart';
import 'view_timetable_page.dart';
import 'timetable_history_page.dart';
import '../profile/edit_profile_page.dart';
import '../chat/admin_chat_list_page.dart';

class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key});

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    _removeDummyText();
  }

  Future<void> _removeDummyText() async {
    try {
      final querySnapshot = await _firestore
          .collection('users')
          .where('fullName', isEqualTo: 'Manthan Wasave')
          .get();

      for (var doc in querySnapshot.docs) {
        Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
        Map<String, dynamic> updates = {};
        data.forEach((key, value) {
          if (value == 'dl') {
            updates[key] = ""; // Replacing with empty string instead of deleting field
          }
        });
        if (updates.isNotEmpty) {
          await doc.reference.update(updates);
          debugPrint("Cleaned up 'dl' dummy text for user: Manthan Wasave");
        }
      }
    } catch (e) {
      debugPrint("Error cleaning up dummy text: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;
    final currentUser = FirebaseAuth.instance.currentUser;

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        title: const Text("Admin Dashboard", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          StreamBuilder<QuerySnapshot>(
            stream: _firestore.collection('chats').where('status', isEqualTo: 'pending').snapshots(),
            builder: (context, snapshot) {
              int pendingCount = 0;
              if (snapshot.hasData) {
                pendingCount = snapshot.data!.docs.length;
              }
              return Stack(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chat_outlined),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const AdminChatListPage())),
                  ),
                  if (pendingCount > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                        child: Text(
                          pendingCount > 9 ? "9+" : pendingCount.toString(),
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
              if (mounted) {
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (context) => const LoginPage()),
                  (route) => false,
                );
              }
            },
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: _firestore.collection('users').doc(currentUser?.uid).snapshots(),
        builder: (context, snapshot) {
          String adminName = "System Admin";
          String? photoUrl;

          if (snapshot.hasData && snapshot.data!.exists) {
            Map<String, dynamic> data = snapshot.data!.data() as Map<String, dynamic>;
            adminName = data['fullName'] ?? "System Admin";
            photoUrl = data['photoUrl'];
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Admin Info Section (Clean UI, removed background box)
                InkWell(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const EditProfilePage())),
                  borderRadius: BorderRadius.circular(15),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
                    child: Row(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: primaryColor.withOpacity(0.2), width: 2),
                          ),
                          child: CircleAvatar(
                            radius: 35,
                            backgroundColor: Colors.transparent,
                            backgroundImage: photoUrl != null && photoUrl.isNotEmpty 
                                ? NetworkImage(photoUrl) 
                                : null,
                            child: photoUrl == null || photoUrl.isEmpty
                              ? Icon(Icons.admin_panel_settings, size: 40, color: primaryColor)
                              : null,
                          ),
                        ),
                        const SizedBox(width: 15),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text("Logged in as Admin", style: TextStyle(color: Colors.grey[600], fontSize: 13, fontWeight: FontWeight.w500)),
                              const SizedBox(height: 2),
                              Text(adminName, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1A1A1A)), overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.grey[100],
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.edit_outlined, color: Colors.grey, size: 20),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 30),

                // Statistics Summary
                SizedBox(
                  height: 120,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _statStreamContainer('users', 'Faculty', primaryColor, Icons.people,
                        query: _firestore.collection('users').where('role', isEqualTo: 'Faculty'),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ManageFacultyPage()))),
                      _statStreamContainer('classes', 'Batches', Colors.orange, Icons.class_rounded,
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ManageClassesPage()))),
                      _statStreamContainer('rooms', 'Rooms', Colors.green, Icons.meeting_room,
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ManageRoomsPage()))),
                      _statStreamContainer('subjects', 'Subjects', Colors.blue, Icons.book,
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ManageSubjectsPage()))),
                    ],
                  ),
                ),
                const SizedBox(height: 30),

                const Text("Management Controls", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 15),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  crossAxisSpacing: 15,
                  mainAxisSpacing: 15,
                  childAspectRatio: 1.1,
                  children: [
                    _buildAdminCard(context, "Manage Faculty", Icons.people_alt_outlined, Colors.indigo, "Add/Edit Staff", onTap: () {
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const ManageFacultyPage()));
                    }),
                    _buildAdminCard(context, "Manage Classes", Icons.class_outlined, Colors.teal, "Batch Settings", onTap: () {
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const ManageClassesPage()));
                    }),
                    _buildAdminCard(context, "Manage Subjects", Icons.auto_stories_outlined, Colors.amber[800]!, "Course List", onTap: () {
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const ManageSubjectsPage()));
                    }),
                    _buildAdminCard(context, "Manage Rooms", Icons.meeting_room_outlined, Colors.deepOrange, "Assign Labs/Class", onTap: () {
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const ManageRoomsPage()));
                    }),
                    _buildAdminCard(context, "Generate Timetable", Icons.bolt, Colors.purple, "Run Algorithm", onTap: () {
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const GenerateTimetablePage()));
                    }),
                    _buildAdminCard(context, "View Timetable", Icons.grid_view_rounded, Colors.blue, "Published Grids", onTap: () {
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const ViewTimetablePage()));
                    }),
                  ],
                ),
                const SizedBox(height: 30),

                const Text("Reports & Logs", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 15),
                _buildCustomPillButton(
                  context, 
                  "Generation History", 
                  Icons.history, 
                  const Color(0xFF4527A0),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const TimetableHistoryPage())),
                ),
                const SizedBox(height: 30),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildCustomPillButton(BuildContext context, String title, IconData icon, Color color, {VoidCallback? onTap}) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFF9F7FD),
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(30),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Row(
              children: [
                Icon(icon, color: color, size: 28),
                const SizedBox(width: 20),
                Expanded(
                  child: Text(
                    title, 
                    style: const TextStyle(
                      fontSize: 18, 
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1A1A1A),
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right, size: 24, color: Color(0xFF333333)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statStreamContainer(String collectionPath, String label, Color color, IconData icon, {Query? query, VoidCallback? onTap}) {
    return StreamBuilder<QuerySnapshot>(
      stream: (query ?? _firestore.collection(collectionPath)).snapshots(),
      builder: (context, snapshot) {
        String count = "...";
        if (snapshot.hasData) {
          count = snapshot.data!.docs.length.toString();
        } else if (snapshot.hasError) {
          count = "!";
        }

        return GestureDetector(
          onTap: onTap,
          child: Container(
            width: 140,
            margin: const EdgeInsets.only(right: 15),
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: color.withOpacity(0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: color, size: 24),
                const SizedBox(height: 8),
                Text(count, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
                Text(label, style: TextStyle(fontSize: 12, color: color.withOpacity(0.8))),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAdminCard(BuildContext context, String title, IconData icon, Color color, String subtitle, {VoidCallback? onTap}) {
    return Card(
      elevation: 4,
      shadowColor: color.withOpacity(0.2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: color.withOpacity(0.1), shape: BoxShape.circle),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(height: 12),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 4),
              Text(subtitle, style: const TextStyle(color: Colors.grey, fontSize: 10)),
            ],
          ),
        ),
      ),
    );
  }
}
