import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FacultyTimetablePage extends StatefulWidget {
  const FacultyTimetablePage({super.key});

  @override
  State<FacultyTimetablePage> createState() => _FacultyTimetablePageState();
}

class _FacultyTimetablePageState extends State<FacultyTimetablePage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  bool isLoading = true;
  String facultySurname = "";
  
  Map<String, Map<int, Map<String, dynamic>>> teacherSchedule = {}; 
  List<dynamic> timeSlots = [];
  final List<String> weekDays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  void initState() {
    super.initState();
    _loadTeacherTimetable();
  }

  Future<void> _loadTeacherTimetable() async {
    setState(() => isLoading = true);
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      DocumentSnapshot userDoc = await _firestore.collection('users').doc(user.uid).get();
      if (!userDoc.exists) return;

      String fullName = userDoc.get('fullName') ?? "";
      facultySurname = fullName.trim().toLowerCase();

      DocumentSnapshot ttDoc = await _firestore.collection('timetables').doc('current').get();
      if (!ttDoc.exists) {
        setState(() => isLoading = false);
        return;
      }

      Map<String, dynamic> data = ttDoc.data() as Map<String, dynamic>;
      Map<String, dynamic> fullSchedule = data['schedule'] as Map<String, dynamic>;
      timeSlots = data['timeSlots'] as List<dynamic>;

      // Re-map the schedule to be teacher-centric
      Map<String, Map<int, Map<String, dynamic>>> tempSchedule = {};

      fullSchedule.forEach((className, days) {
        days.forEach((day, slots) {
          List<dynamic> daySlots = slots as List<dynamic>;
          for (int i = 0; i < daySlots.length; i++) {
            var cell = daySlots[i];
            if (cell == null) continue;

            if (cell['type'] == 'Practical') {
              // Handle multi-batch practicals
              final List<dynamic> batches = cell['batches'] ?? [];
              for (var batch in batches) {
                if (batch['fac']?.toString().toLowerCase().trim() == facultySurname) {
                  tempSchedule.putIfAbsent(day, () => {});
                  tempSchedule[day]![i] = {
                    'sub': batch['sub'],
                    'room': batch['room'],
                    'class': "$className (${batch['batch']})",
                    'type': 'Practical',
                    'color': cell['color'] ?? "0xFFFFF3E0",
                  };
                }
              }
            } else if (cell['fac']?.toString().toLowerCase().trim() == facultySurname) {
              // Handle normal lectures
              tempSchedule.putIfAbsent(day, () => {});
              tempSchedule[day]![i] = {
                'sub': cell['sub'],
                'room': cell['room'],
                'class': className,
                'type': cell['type'],
                'color': cell['color'] ?? "0xFFE8EAF6",
              };
            }
          }
        });
      });

      setState(() {
        teacherSchedule = tempSchedule;
      });
    } catch (e) {
      debugPrint("Error loading teacher timetable: $e");
    } finally {
      setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final availableDays = weekDays.where((d) => teacherSchedule.containsKey(d)).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text("My Weekly Schedule", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : teacherSchedule.isEmpty
              ? _buildNoDataView()
              : SingleChildScrollView(
                  scrollDirection: Axis.vertical,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Table(
                        defaultColumnWidth: const FixedColumnWidth(160),
                        border: TableBorder.all(color: Colors.grey[300]!, width: 1),
                        children: [
                          // Header Row
                          TableRow(
                            decoration: BoxDecoration(color: primaryColor.withOpacity(0.1)),
                            children: [
                              const Padding(padding: EdgeInsets.all(12), child: Text("Time Slot", style: TextStyle(fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                              ...availableDays.map((day) => Padding(padding: const EdgeInsets.all(12), child: Text(day, style: const TextStyle(fontWeight: FontWeight.bold), textAlign: TextAlign.center))).toList(),
                            ],
                          ),
                          // Time Slot Rows
                          ...List.generate(timeSlots.length, (slotIdx) {
                            final slotInfo = timeSlots[slotIdx] as Map<String, dynamic>;
                            final bool isBreak = slotInfo['type'] == 'break';

                            return TableRow(
                              children: [
                                // Time Column
                                Container(
                                  height: 110,
                                  padding: const EdgeInsets.all(8),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(slotInfo['start'] ?? "", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                      const Text("to", style: TextStyle(fontSize: 9, color: Colors.grey)),
                                      Text(slotInfo['end'] ?? "", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                      if (isBreak) 
                                        Text(slotInfo['name'] ?? "BREAK", style: const TextStyle(fontSize: 10, color: Colors.orange, fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                                ),
                                // Days Columns
                                ...availableDays.map((day) {
                                  final cell = teacherSchedule[day]?[slotIdx];

                                  if (isBreak) {
                                    return Container(
                                      height: 110,
                                      color: Colors.grey[100],
                                      alignment: Alignment.center,
                                      child: const Text("-", style: TextStyle(color: Colors.grey)),
                                    );
                                  }

                                  if (cell == null) {
                                    return Container(
                                      height: 110,
                                      alignment: Alignment.center,
                                      child: const Text("FREE", style: TextStyle(color: Colors.grey, fontSize: 11)),
                                    );
                                  }

                                  final Color cellColor = Color(int.parse(cell['color']));

                                  return Container(
                                    height: 110,
                                    margin: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: cellColor,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: primaryColor.withOpacity(0.2)),
                                    ),
                                    padding: const EdgeInsets.all(8),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          cell['sub'] ?? "",
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          cell['class'] ?? "",
                                          style: const TextStyle(fontSize: 10, color: Colors.black87, fontWeight: FontWeight.bold),
                                          textAlign: TextAlign.center,
                                        ),
                                        Text(
                                          "Room: ${cell['room'] ?? ""}",
                                          style: const TextStyle(fontSize: 10, fontStyle: FontStyle.italic),
                                          textAlign: TextAlign.center,
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ],
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                ),
    );
  }

  Widget _buildNoDataView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.calendar_today_outlined, size: 80, color: Colors.grey[300]),
          const SizedBox(height: 15),
          const Text("No classes assigned to you in the current timetable.", style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }
}
