import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../login/login_page.dart';
import '../profile/edit_profile_page.dart';
import '../profile/faculty_timetable_page.dart';
import '../profile/today_view_page.dart';
import '../profile/my_subjects_page.dart';
import '../admin/view_timetable_page.dart';
import '../admin/timetable_history_page.dart';
import '../services/notification_service.dart';
import '../chat/chat_page.dart';

class FacultyHomePage extends StatefulWidget {
  const FacultyHomePage({super.key});

  @override
  State<FacultyHomePage> createState() => _FacultyHomePageState();
}

class _FacultyHomePageState extends State<FacultyHomePage> {
  String facultyName = "Faculty";
  String? photoUrl;
  bool isLoading = true;
  Map<String, dynamic>? nextClass;
  StreamSubscription? _timetableSubscription;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _fetchFacultyData();
    _setupTimetableListener();
    // Refresh the "Next Class" status every minute as time progresses
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (mounted && facultyName != "Faculty" && !isLoading) {
        _findAndScheduleNextClasses(facultyName.trim().toLowerCase());
      }
    });
  }

  @override
  void dispose() {
    _timetableSubscription?.cancel();
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _setupTimetableListener() {
    _timetableSubscription = FirebaseFirestore.instance
        .collection('timetables')
        .doc('current')
        .snapshots()
        .listen((snapshot) {
      if (snapshot.exists && facultyName != "Faculty") {
        _findAndScheduleNextClasses(facultyName.trim().toLowerCase());
      }
    });
  }

  Future<void> _fetchFacultyData() async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        DocumentSnapshot userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        if (userDoc.exists) {
          Map<String, dynamic> data = userDoc.data() as Map<String, dynamic>;
          setState(() {
            facultyName = data['fullName'] ?? user.displayName ?? "Faculty Member";
            photoUrl = data['photoUrl'];
          });

          String searchName = facultyName.trim().toLowerCase();
          await _findAndScheduleNextClasses(searchName);
        }
      }
    } catch (e) {
      debugPrint("Error fetching faculty data: $e");
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> _findAndScheduleNextClasses(String teacherSearchName) async {
    try {
      DocumentSnapshot ttDoc = await FirebaseFirestore.instance.collection('timetables').doc('current').get();
      if (!ttDoc.exists) {
        if (mounted) setState(() => nextClass = null);
        return;
      }

      Map<String, dynamic> data = ttDoc.data() as Map<String, dynamic>;
      Map<String, dynamic> schedule = data['schedule'] as Map<String, dynamic>;
      List<dynamic> timeSlots = data['timeSlots'] as List<dynamic>;

      // Use English locale to ensure 'Mon', 'Tue' etc. match the keys in the engine
      String currentDay = DateFormat('EEE', 'en_US').format(DateTime.now());
      DateTime now = DateTime.now();

      Map<String, dynamic>? foundNext;
      
      // Cancel old lecture reminders before scheduling new ones
      await NotificationService.cancelAllNotifications();

      for (var className in schedule.keys) {
        var daySchedule = schedule[className][currentDay];
        if (daySchedule == null) continue;

        for (int i = 0; i < daySchedule.length; i++) {
          var cell = daySchedule[i];
          if (cell == null) continue;
          var slot = timeSlots[i];

          void checkAndSchedule(String sub, String room, String displayClass) {
            try {
              DateTime slotStartTime = DateFormat("HH:mm").parse(slot['start']);
              DateTime slotEndTime = DateFormat("HH:mm").parse(slot['end']);
              
              DateTime fullSlotStart = DateTime(now.year, now.month, now.day, slotStartTime.hour, slotStartTime.minute);
              DateTime fullSlotEnd = DateTime(now.year, now.month, now.day, slotEndTime.hour, slotEndTime.minute);

              // Check if the class is either currently ongoing or starting in the future
              if (fullSlotEnd.isAfter(now)) {
                bool isOngoing = now.isAfter(fullSlotStart) || now.isAtSameMomentAs(fullSlotStart);

                // Schedule notification ONLY for future classes (10 mins before)
                if (!isOngoing) {
                  NotificationService.scheduleLectureNotification(
                    id: (i + className.hashCode + sub.hashCode).abs(),
                    title: "Upcoming: $sub",
                    body: "Class: $displayClass at ${slot['start']} in $room",
                    scheduledTime: fullSlotStart,
                  );
                }

                // Logic to pick the best "Next Class" for the dashboard
                if (foundNext == null) {
                  foundNext = {
                    'sub': sub,
                    'class': displayClass,
                    'time': slot['start'],
                    'room': room,
                    'dateTime': fullSlotStart,
                    'isOngoing': isOngoing,
                  };
                } else {
                  bool currentIsOngoing = isOngoing;
                  bool foundIsOngoing = foundNext!['isOngoing'] ?? false;

                  if (currentIsOngoing && !foundIsOngoing) {
                    // Ongoing class always takes priority over future ones
                    foundNext = {
                      'sub': sub,
                      'class': displayClass,
                      'time': slot['start'],
                      'room': room,
                      'dateTime': fullSlotStart,
                      'isOngoing': true,
                    };
                  } else if (currentIsOngoing == foundIsOngoing) {
                    // If both are ongoing (rare) or both are upcoming, pick the one that starts sooner
                    if (fullSlotStart.isBefore(foundNext!['dateTime'])) {
                      foundNext = {
                        'sub': sub,
                        'class': displayClass,
                        'time': slot['start'],
                        'room': room,
                        'dateTime': fullSlotStart,
                        'isOngoing': currentIsOngoing,
                      };
                    }
                  }
                }
              }
            } catch (e) {
              debugPrint("Error parsing time slot: $e");
            }
          }

          if (cell['type'] == 'Practical') {
            final List<dynamic> batches = cell['batches'] ?? [];
            for (var batch in batches) {
              if (batch['fac']?.toString().toLowerCase().trim() == teacherSearchName) {
                checkAndSchedule(batch['sub'], batch['room'], "$className (${batch['batch']})");
              }
            }
          } else if (cell['fac']?.toString().toLowerCase().trim() == teacherSearchName) {
            checkAndSchedule(cell['sub'], cell['room'], className);
          }
        }
      }

      if (mounted) {
        setState(() {
          nextClass = foundNext;
        });
      }
    } catch (e) {
      debugPrint("Error finding next class: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Faculty Dashboard", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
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
      body: isLoading 
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _fetchFacultyData,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: primaryColor.withOpacity(0.1),
                        backgroundImage: photoUrl != null ? NetworkImage(photoUrl!) : null,
                        child: photoUrl == null 
                          ? Icon(Icons.person, size: 35, color: primaryColor)
                          : null,
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("Welcome back,", style: TextStyle(color: Colors.grey[600], fontSize: 14)),
                            Text("Prof. $facultyName", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 30),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: nextClass != null 
                          ? [primaryColor, primaryColor.withBlue(200)]
                          : [Colors.grey[400]!, Colors.grey[600]!]
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: (nextClass != null ? primaryColor : Colors.grey).withOpacity(0.3), 
                          blurRadius: 10, 
                          offset: const Offset(0, 5)
                        )
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              nextClass != null && (nextClass!['isOngoing'] ?? false)
                                ? "Current Session" 
                                : "Upcoming Session", 
                              style: const TextStyle(color: Colors.white70, fontSize: 14)
                            ),
                            if (nextClass != null)
                              const Icon(Icons.notifications_active, color: Colors.white, size: 20),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          nextClass != null 
                            ? "${nextClass!['sub']} - ${nextClass!['class']}" 
                            : (DateFormat('EEE', 'en_US').format(DateTime.now()) == 'Sun' ? "Happy Sunday!" : "No more classes today"),
                          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        if (nextClass != null) ...[
                          Row(
                            children: [
                              const Icon(Icons.access_time, color: Colors.white70, size: 16),
                              const SizedBox(width: 5),
                              Text(nextClass!['time'], style: const TextStyle(color: Colors.white70)),
                              const SizedBox(width: 15),
                              const Icon(Icons.location_on_outlined, color: Colors.white70, size: 16),
                              const SizedBox(width: 5),
                              Text("Room: ${nextClass!['room']}", style: const TextStyle(color: Colors.white70)),
                            ],
                          ),
                        ] else ...[
                          const Text("You are free for the rest of the day!", style: TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),

                  const Text("Core Features", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 15),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    crossAxisSpacing: 15,
                    mainAxisSpacing: 15,
                    childAspectRatio: 1.1,
                    children: [
                      _buildMenuCard(
                        context,
                        "My Timetable",
                        Icons.calendar_month_outlined,
                        primaryColor,
                        "Weekly Grid",
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const FacultyTimetablePage())),
                      ),
                      _buildMenuCard(
                        context, 
                        "Today's View", 
                        Icons.today, 
                        Colors.orange, 
                        "Daily Schedule", 
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const TodayViewPage())),
                      ),
                      _buildMenuCard(
                        context, 
                        "My Subjects", 
                        Icons.book_outlined, 
                        Colors.blue, 
                        "Course Management", 
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const MySubjectsPage())),
                      ),
                      _buildMenuCard(
                        context, 
                        "View Timetable", 
                        Icons.grid_view_rounded, 
                        Colors.blue, 
                        "Published Grids", 
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ViewTimetablePage())),
                      ),
                    ],
                  ),
                  const SizedBox(height: 30),

                  // Modern Floating Chat Box
                  _buildChatBanner(context),
                  const SizedBox(height: 30),

                  const Text("Reports & Updates", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 15),
                  _buildPillButton(
                    context, 
                    "Timetable History", 
                    Icons.history, 
                    const Color(0xFF4527A0),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const TimetableHistoryPage())),
                  ),
                  const SizedBox(height: 20),

                  const Text("Account Management", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 15),
                  _buildPillButton(
                    context, 
                    "Update Profile", 
                    Icons.person_outline, 
                    const Color(0xFF4527A0),
                    onTap: () async {
                      final updated = await Navigator.push(context, MaterialPageRoute(builder: (context) => const EditProfilePage()));
                      if (updated == true) {
                        _fetchFacultyData();
                      }
                    },
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
    );
  }

  void _openAdminChat(BuildContext context) async {
    // 1. Find the admin user ID
    final adminQuery = await FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'Admin')
        .limit(1)
        .get();

    if (adminQuery.docs.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("No admin found to contact.")),
        );
      }
      return;
    }

    final adminData = adminQuery.docs.first.data();
    final adminId = adminQuery.docs.first.id;
    final adminName = adminData['fullName'] ?? "System Admin";

    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ChatPage(
            otherUserId: adminId,
            otherUserName: adminName,
            isAdminView: false,
          ),
        ),
      );
    }
  }

  Widget _buildChatBanner(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 100,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.teal.withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -20,
            top: -20,
            child: CircleAvatar(
              radius: 40,
              backgroundColor: Colors.teal.withOpacity(0.05),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _openAdminChat(context),
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.teal.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.forum_rounded, color: Colors.teal, size: 28),
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Need a Schedule Change?",
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF1A1A1A)),
                          ),
                          Text(
                            "Chat directly with the Admin",
                            style: TextStyle(color: Colors.grey[600], fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.teal,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 14),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPillButton(BuildContext context, String title, IconData icon, Color color, {VoidCallback? onTap}) {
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

  Widget _buildMenuCard(BuildContext context, String title, IconData icon, Color color, String subtitle, {VoidCallback? onTap}) {
    return Card(
      elevation: 4,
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
              Icon(icon, color: color, size: 30),
              const SizedBox(height: 12),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              Text(subtitle, style: TextStyle(color: Colors.grey[600], fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}
