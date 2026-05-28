import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

class TodayViewPage extends StatefulWidget {
  const TodayViewPage({super.key});

  @override
  State<TodayViewPage> createState() => _TodayViewPageState();
}

class _TodayViewPageState extends State<TodayViewPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  bool isLoading = true;
  String today = "";
  List<Map<String, dynamic>> todaysClasses = [];

  @override
  void initState() {
    super.initState();
    today = DateFormat('EEE', 'en_US').format(DateTime.now());
    _loadTodaysClasses();
  }

  Future<void> _loadTodaysClasses() async {
    setState(() => isLoading = true);
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      // Ensure 'today' matches Firestore keys (English)
      today = DateFormat('EEE', 'en_US').format(DateTime.now());

      // 1. Get Faculty Name from users collection
      DocumentSnapshot userDoc = await _firestore.collection('users').doc(user.uid).get();
      if (!userDoc.exists) return;

      String fullName = userDoc.get('fullName') ?? "";
      String teacherName = fullName.trim().toLowerCase();

      // 2. Get Current Timetable
      DocumentSnapshot ttDoc = await _firestore.collection('timetables').doc('current').get();
      if (!ttDoc.exists) {
        setState(() {
          todaysClasses = [];
          isLoading = false;
        });
        return;
      }

      Map<String, dynamic> data = ttDoc.data() as Map<String, dynamic>;
      Map<String, dynamic> schedule = data['schedule'] as Map<String, dynamic>;
      List<dynamic> timeSlots = data['timeSlots'] as List<dynamic>;

      List<Map<String, dynamic>> allEntries = [];

      // 3. Scan all classes for today's sessions for this faculty
      schedule.forEach((className, classDays) {
        var daySchedule = classDays[today];
        if (daySchedule == null) return;

        for (int i = 0; i < daySchedule.length; i++) {
          var cell = daySchedule[i];
          if (cell == null) continue;
          var slot = timeSlots[i];

          if (cell['type'] == 'Practical') {
            final List<dynamic> batches = cell['batches'] ?? [];
            for (var batch in batches) {
              if (batch['fac']?.toString().toLowerCase().trim() == teacherName) {
                allEntries.add({
                  'slotIdx': i,
                  'className': className.toString().trim(),
                  'sub': (batch['sub'] ?? "").toString().trim(),
                  'room': (batch['room'] ?? "").toString().trim(),
                  'batch': (batch['batch'] ?? "").toString().trim(),
                  'type': 'Practical',
                  'color': cell['color'] ?? "0xFFFFF3E0",
                  'start': slot['start'].toString().trim(),
                  'end': slot['end'].toString().trim(),
                });
              }
            }
          } else if (cell['fac']?.toString().toLowerCase().trim() == teacherName) {
            allEntries.add({
              'slotIdx': i,
              'className': className.toString().trim(),
              'sub': (cell['sub'] ?? "").toString().trim(),
              'room': (cell['room'] ?? "").toString().trim(),
              'batch': null,
              'type': cell['type']?.toString().trim() ?? "Lecture",
              'color': cell['color'] ?? "0xFFE8EAF6",
              'start': slot['start'].toString().trim(),
              'end': slot['end'].toString().trim(),
            });
          }
        }
      });

      // 4. Merge consecutive slots for the exact same session (Class, Sub, Room, Batch)
      // We use case-insensitive comparison for grouping
      allEntries.sort((a, b) {
        int c = a['className'].toLowerCase().compareTo(b['className'].toLowerCase());
        if (c != 0) return c;
        c = a['sub'].toLowerCase().compareTo(b['sub'].toLowerCase());
        if (c != 0) return c;
        c = a['room'].toLowerCase().compareTo(b['room'].toLowerCase());
        if (c != 0) return c;
        c = (a['batch'] ?? "").toLowerCase().compareTo((b['batch'] ?? "").toLowerCase());
        if (c != 0) return c;
        return a['slotIdx'].compareTo(b['slotIdx']);
      });

      List<Map<String, dynamic>> timeMerged = [];
      for (var entry in allEntries) {
        if (timeMerged.isEmpty) {
          timeMerged.add(Map<String, dynamic>.from(entry));
        } else {
          var last = timeMerged.last;
          bool isSameSession = 
            last['className'].toLowerCase() == entry['className'].toLowerCase() &&
            last['sub'].toLowerCase() == entry['sub'].toLowerCase() &&
            last['room'].toLowerCase() == entry['room'].toLowerCase() &&
            (last['batch'] ?? "").toLowerCase() == (entry['batch'] ?? "").toLowerCase();

          // Check if slots are consecutive by index or by time
          bool isConsecutive = last['slotIdx'] == entry['slotIdx'] - 1 || last['end'] == entry['start'];

          if (isSameSession && isConsecutive) {
            last['end'] = entry['end'];
            last['slotIdx'] = entry['slotIdx'];
          } else {
            timeMerged.add(Map<String, dynamic>.from(entry));
          }
        }
      }

      // 5. Group multiple batches of the same session occurring at the same time
      // Sort by className, sub, room, start, end
      timeMerged.sort((a, b) {
        int c = a['className'].toLowerCase().compareTo(b['className'].toLowerCase());
        if (c != 0) return c;
        c = a['sub'].toLowerCase().compareTo(b['sub'].toLowerCase());
        if (c != 0) return c;
        c = a['room'].toLowerCase().compareTo(b['room'].toLowerCase());
        if (c != 0) return c;
        c = a['start'].compareTo(b['start']);
        if (c != 0) return c;
        return a['end'].compareTo(b['end']);
      });

      List<Map<String, dynamic>> batchMerged = [];
      for (var entry in timeMerged) {
        if (batchMerged.isEmpty) {
          batchMerged.add(Map<String, dynamic>.from(entry));
        } else {
          var last = batchMerged.last;
          bool isSameTimeAndSession = 
            last['className'].toLowerCase() == entry['className'].toLowerCase() &&
            last['sub'].toLowerCase() == entry['sub'].toLowerCase() &&
            last['room'].toLowerCase() == entry['room'].toLowerCase() &&
            last['start'] == entry['start'] &&
            last['end'] == entry['end'];

          if (isSameTimeAndSession) {
            if (last['batch'] != null && entry['batch'] != null) {
              List<String> lastBatches = last['batch'].toString().split(', ');
              if (!lastBatches.contains(entry['batch'].toString())) {
                last['batch'] = "${last['batch']}, ${entry['batch']}";
              }
            }
          } else {
            batchMerged.add(Map<String, dynamic>.from(entry));
          }
        }
      }

      // 6. Convert to final display format
      List<Map<String, dynamic>> finalClasses = batchMerged.map((m) {
        String displayClassName = m['className'];
        if (m['batch'] != null && m['batch'].toString().isNotEmpty) {
          displayClassName += " (${m['batch']})";
        }
        return {
          'time': "${m['start']} - ${m['end']}",
          'sub': m['sub'],
          'room': m['room'],
          'className': displayClassName,
          'type': m['type'],
          'color': m['color'],
          'startTime': m['start'],
        };
      }).toList();

      // Final sort by time for the UI
      finalClasses.sort((a, b) => a['startTime'].compareTo(b['startTime']));

      setState(() {
        todaysClasses = finalClasses;
      });
    } catch (e) {
      debugPrint("Error loading today's classes: $e");
    } finally {
      setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text("Today's Schedule ($today)", style: const TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : todaysClasses.isEmpty
              ? _buildEmptyState()
              : RefreshIndicator(
                  onRefresh: _loadTodaysClasses,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(20),
                    itemCount: todaysClasses.length,
                    itemBuilder: (context, index) {
                      final cls = todaysClasses[index];
                      Color cardColor = Color(int.parse(cls['color']));

                      return Card(
                        elevation: 3,
                        margin: const EdgeInsets.only(bottom: 15),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(15),
                            border: Border(left: BorderSide(color: primaryColor, width: 5)),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                            title: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(cls['time'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: cardColor.withOpacity(0.8), 
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: cardColor)
                                  ),
                                  child: Text(cls['type'], style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 8),
                                Text(cls['sub'], style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: primaryColor)),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(Icons.school, size: 14, color: Colors.grey),
                                    const SizedBox(width: 5),
                                    Text(cls['className'], style: const TextStyle(fontWeight: FontWeight.w500)),
                                    const SizedBox(width: 15),
                                    const Icon(Icons.location_on, size: 14, color: Colors.grey),
                                    const SizedBox(width: 5),
                                    Text("Room: ${cls['room']}"),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.event_available, size: 80, color: Colors.grey[300]),
          const SizedBox(height: 10),
          const Text("No classes scheduled for today.", style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 5),
          const Text("You're free!", style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
