import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../services/notification_service.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

class ViewTimetablePage extends StatelessWidget {
  const ViewTimetablePage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text("Select Timetable", style: TextStyle(fontWeight: FontWeight.bold)),
          bottom: const TabBar(
            tabs: [
              Tab(text: "Classes", icon: Icon(Icons.class_)),
              Tab(text: "Labs", icon: Icon(Icons.biotech)),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildClassesTab(context),
            _buildLabsTab(context),
          ],
        ),
      ),
    );
  }

  Widget _buildClassesTab(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('classes').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(child: Text("No classes found."));
        }

        final classes = snapshot.data!.docs;

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: classes.length,
          itemBuilder: (context, index) {
            final data = classes[index].data() as Map<String, dynamic>;
            final className = "${data['year']} - Div ${data['division']}";
            return Card(
              elevation: 4,
              margin: const EdgeInsets.symmetric(vertical: 8),
              child: ListTile(
                title: Text(className, style: const TextStyle(fontWeight: FontWeight.bold)),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ClassTimetableDetailsPage(className: className),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLabsTab(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('rooms').where('type', isEqualTo: 'Lab').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(child: Text("No labs found."));
        }

        final labs = snapshot.data!.docs;

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: labs.length,
          itemBuilder: (context, index) {
            final data = labs[index].data() as Map<String, dynamic>;
            final labName = data['name'] ?? "Unknown Lab";
            return Card(
              elevation: 4,
              margin: const EdgeInsets.symmetric(vertical: 8),
              child: ListTile(
                title: Text(labName, style: const TextStyle(fontWeight: FontWeight.bold)),
                leading: const Icon(Icons.science, color: Colors.orange),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => LabTimetableDetailsPage(labName: labName),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}

class ClassTimetableDetailsPage extends StatefulWidget {
  final String className;
  const ClassTimetableDetailsPage({super.key, required this.className});

  @override
  State<ClassTimetableDetailsPage> createState() => _ClassTimetableDetailsPageState();
}

class _ClassTimetableDetailsPageState extends State<ClassTimetableDetailsPage> {
  final List<Map<String, dynamic>> _history = [];
  final List<String> weekDaysSequence = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _checkAdminStatus();
  }

  Future<void> _checkAdminStatus() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists && doc.data()?['role'] == 'Admin') {
        if (mounted) setState(() => _isAdmin = true);
      }
    }
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
    super.dispose();
  }

  Future<void> _notifyFacultyUpdate() async {
    try {
      await NotificationService.sendBroadcastNotification(
        title: "Timetable Updated",
        body: "The timetable for ${widget.className} has been modified. Please check the latest schedule.",
      );
    } catch (e) {
      debugPrint("Error notifying faculty: $e");
    }
  }

  Future<void> _generatePdf(Map<String, dynamic> schedule, List<dynamic> timeSlots, List<String> availableDays) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(20),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text("Timetable: ${widget.className}", style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 10),
              pw.Table(
                border: pw.TableBorder.all(),
                children: [
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text("TIME", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8)),
                      ),
                      ...availableDays.map((day) => pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(day.toUpperCase(), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8)),
                      )).toList(),
                    ],
                  ),
                  ...List.generate(timeSlots.length, (slotIdx) {
                    final slotInfo = timeSlots[slotIdx] as Map<String, dynamic>;
                    final bool isBreak = slotInfo['type'] == 'break';

                    return pw.TableRow(
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text("${slotInfo['start']} - ${slotInfo['end']}", style: pw.TextStyle(fontSize: 7)),
                              if (isBreak) pw.Text(slotInfo['name'] ?? "BREAK", style: pw.TextStyle(fontSize: 7, color: PdfColors.orange)),
                            ],
                          ),
                        ),
                        ...availableDays.map((day) {
                          final List<dynamic> daySlots = schedule[day];
                          if (slotIdx >= daySlots.length) return pw.Padding(padding: const pw.EdgeInsets.all(4), child: pw.Text(""));

                          final cell = daySlots[slotIdx];
                          if (isBreak) return pw.Padding(padding: const pw.EdgeInsets.all(4), child: pw.Text("---", style: const pw.TextStyle(fontSize: 7)));
                          if (cell == null) return pw.Padding(padding: const pw.EdgeInsets.all(4), child: pw.Text("FREE", style: pw.TextStyle(color: PdfColors.grey400, fontSize: 7)));

                          if (cell['type'] == 'Practical') {
                            final List<dynamic> batches = cell['batches'] ?? [];

                            if (batches.isEmpty) {
                              return pw.Padding(
                                padding: const pw.EdgeInsets.all(2),
                                child: pw.Column(
                                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                                  children: [
                                    pw.Text(cell['sub'] ?? "", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 6)),
                                    pw.Text(cell['fac'] ?? "", style: const pw.TextStyle(fontSize: 5)),
                                    pw.Text("Room: ${cell['room'] ?? ""}", style: const pw.TextStyle(fontSize: 5)),
                                  ],
                                ),
                              );
                            }

                            return pw.Padding(
                              padding: const pw.EdgeInsets.all(2),
                              child: pw.Column(
                                children: batches.map((b) => pw.Container(
                                  margin: const pw.EdgeInsets.only(bottom: 1),
                                  child: pw.Row(
                                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                                    children: [
                                      pw.Text("${b['batch']}: ${b['sub']}", style: pw.TextStyle(fontSize: 6, fontWeight: pw.FontWeight.bold)),
                                      pw.Spacer(),
                                      pw.Text("${b['fac']} (${b['room']})", style: const pw.TextStyle(fontSize: 5)),
                                    ],
                                  ),
                                )).toList(),
                              ),
                            );
                          }

                          return pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(cell['sub'] ?? "", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8)),
                                pw.Text(cell['fac'] ?? "", style: const pw.TextStyle(fontSize: 7)),
                                pw.Text("Room: ${cell['room'] ?? ""}", style: const pw.TextStyle(fontSize: 7)),
                              ],
                            ),
                          );
                        }).toList(),
                      ],
                    );
                  }),
                ],
              ),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(onLayout: (PdfPageFormat format) async => pdf.save());
  }

  Future<void> _handleMove({required String fromDay, required int fromIdx, required String toDay, required int toIdx}) async {
    try {
      final docRef = FirebaseFirestore.instance.collection('timetables').doc('current');
      final doc = await docRef.get();
      if (!doc.exists) return;

      Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
      Map<String, dynamic> schedule = Map<String, dynamic>.from(data['schedule']);
      List<dynamic> timeSlots = data['timeSlots'] as List<dynamic>;

      _history.add(Map<String, dynamic>.from(schedule));
      if (_history.length > 10) _history.removeAt(0);

      Map<String, dynamic> fromClassSchedule = Map<String, dynamic>.from(schedule[widget.className]);
      List<dynamic> fromDaySlots = List.from(fromClassSchedule[fromDay]);
      List<dynamic> toDaySlots = (fromDay == toDay) ? fromDaySlots : List.from(fromClassSchedule[toDay]);

      var sourceCell = fromDaySlots[fromIdx];
      if (sourceCell == null) return;

      bool isSourcePractical = sourceCell['type'] == 'Practical';

      if (isSourcePractical) {
        if (toIdx + 1 >= toDaySlots.length || (timeSlots[toIdx + 1]['type'] == 'break')) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Cannot move Practical: consecutive slot unavailable or break."), backgroundColor: Colors.red));
          return;
        }
        if (fromDay == toDay && (toIdx == fromIdx + 1 || toIdx == fromIdx - 1)) return;
      }

      var targetCell = toDaySlots[toIdx];
      if (targetCell != null && targetCell['isContinuation'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please drop on the start of a practical block."), backgroundColor: Colors.red));
        return;
      }

      String? conflict = await _checkConflicts(toDay, toIdx, sourceCell['fac'] ?? "", sourceCell['room'] ?? "", widget.className, isSourcePractical);
      if (conflict != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Conflict: $conflict"), backgroundColor: Colors.red));
        return;
      }

      if (isSourcePractical) {
        var sourceCell2 = fromDaySlots[fromIdx + 1];
        var targetCell1 = toDaySlots[toIdx];
        var targetCell2 = toDaySlots[toIdx + 1];

        toDaySlots[toIdx] = sourceCell;
        toDaySlots[toIdx + 1] = sourceCell2;
        fromDaySlots[fromIdx] = targetCell1;
        fromDaySlots[fromIdx + 1] = targetCell2;

        _cleanupCell(fromDaySlots, fromIdx);
        _cleanupCell(fromDaySlots, fromIdx + 1);
        _cleanupCell(toDaySlots, toIdx);
        _cleanupCell(toDaySlots, toIdx + 1);
      } else {
        bool isTargetPractical = targetCell != null && targetCell['type'] == 'Practical';
        if (isTargetPractical) {
          if (fromIdx + 1 >= fromDaySlots.length || timeSlots[fromIdx + 1]['type'] == 'break') {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Cannot swap: Practical won't fit at source position."), backgroundColor: Colors.red));
            return;
          }
          var targetCell2 = toDaySlots[toIdx + 1];
          toDaySlots[toIdx] = sourceCell;
          toDaySlots[toIdx + 1] = fromDaySlots[fromIdx + 1];
          fromDaySlots[fromIdx] = targetCell;
          fromDaySlots[fromIdx + 1] = targetCell2;

          _cleanupCell(toDaySlots, toIdx + 1);
        } else {
          var targetCell1 = toDaySlots[toIdx];
          toDaySlots[toIdx] = sourceCell;
          fromDaySlots[fromIdx] = targetCell1;
        }
      }

      fromClassSchedule[fromDay] = fromDaySlots;
      fromClassSchedule[toDay] = toDaySlots;
      schedule[widget.className] = fromClassSchedule;

      await docRef.update({'schedule': schedule});
      _notifyFacultyUpdate();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Timetable updated successfully"), backgroundColor: Colors.green));
      }
    } catch (e) {
      debugPrint("Error swapping slot: $e");
    }
  }

  void _cleanupCell(List<dynamic> slots, int idx) {
    if (idx < 0 || idx >= slots.length) return;
    if (slots[idx] != null && slots[idx]['type'] != 'Practical') {
      slots[idx] = Map<String, dynamic>.from(slots[idx]);
      slots[idx].remove('isContinuation');
    }
  }

  Future<void> _saveSlot(String day, int slotIdx, String sub, String fac, String room, String type) async {
    try {
      final docRef = FirebaseFirestore.instance.collection('timetables').doc('current');
      final doc = await docRef.get();
      if (!doc.exists) return;

      Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
      Map<String, dynamic> schedule = Map<String, dynamic>.from(data['schedule']);
      Map<String, dynamic> fromClassSchedule = Map<String, dynamic>.from(schedule[widget.className]);
      List<dynamic> daySlots = List.from(fromClassSchedule[day]);

      _history.add(Map<String, dynamic>.from(schedule));
      if (_history.length > 10) _history.removeAt(0);

      if (type == 'Free') {
        daySlots[slotIdx] = null;
      } else {
        daySlots[slotIdx] = {
          'sub': sub,
          'fac': fac,
          'room': room,
          'type': type,
          'color': type == 'Practical' ? '0xFFFFF3E0' : '0xFFE8EAF6',
        };
      }

      fromClassSchedule[day] = daySlots;
      schedule[widget.className] = fromClassSchedule;

      await docRef.update({'schedule': schedule});
      _notifyFacultyUpdate();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Timetable updated"), backgroundColor: Colors.green));
      }
    } catch (e) {
      debugPrint("Error saving slot: $e");
    }
  }

  Future<void> _editSlot(String day, int slotIdx, Map<String, dynamic>? currentCell) async {
    if (currentCell?['isContinuation'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please edit the first slot of the practical block.")));
      return;
    }

    final subjectsSnap = await FirebaseFirestore.instance.collection('subjects').get();
    final facultySnap = await FirebaseFirestore.instance.collection('users').where('role', isEqualTo: 'Faculty').get();
    final roomsSnap = await FirebaseFirestore.instance.collection('rooms').get();

    final List<String> subjects = subjectsSnap.docs.map((d) => (d['name'] as String).trim()).toSet().toList();
    final List<String> faculty = facultySnap.docs.map((d) => (d['fullName'] as String).trim()).toSet().toList();
    final List<String> rooms = roomsSnap.docs.map((d) => (d['name'] as String).trim()).toSet().toList();

    String selectedType = currentCell?['type'] ?? 'Lecture';
    String? selectedSub = currentCell?['sub']?.toString().trim();
    String? selectedFac = currentCell?['fac']?.toString().trim();
    String? selectedRoom = currentCell?['room']?.toString().trim();

    selectedSub ??= subjects.isNotEmpty ? subjects.first : "";
    selectedFac ??= faculty.isNotEmpty ? faculty.first : "";
    selectedRoom ??= rooms.isNotEmpty ? rooms.first : "";

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text("Edit Slot: $day, Slot ${slotIdx + 1}"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedType,
                  decoration: const InputDecoration(labelText: "Type"),
                  items: ['Lecture', 'Practical', 'Free'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (val) => setDialogState(() => selectedType = val!),
                ),
                if (selectedType != 'Free') ...[
                  DropdownButtonFormField<String>(
                    value: subjects.contains(selectedSub) ? selectedSub : (subjects.isNotEmpty ? subjects.first : null),
                    decoration: const InputDecoration(labelText: "Subject"),
                    items: subjects.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                    onChanged: (val) => setDialogState(() => selectedSub = val!),
                  ),
                  DropdownButtonFormField<String>(
                    value: faculty.contains(selectedFac) ? selectedFac : (faculty.isNotEmpty ? faculty.first : null),
                    decoration: const InputDecoration(labelText: "Faculty"),
                    items: faculty.map((f) => DropdownMenuItem(value: f, child: Text(f))).toList(),
                    onChanged: (val) => setDialogState(() => selectedFac = val!),
                  ),
                  DropdownButtonFormField<String>(
                    value: rooms.contains(selectedRoom) ? selectedRoom : (rooms.isNotEmpty ? rooms.first : null),
                    decoration: const InputDecoration(labelText: "Room"),
                    items: rooms.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                    onChanged: (val) => setDialogState(() => selectedRoom = val!),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                _saveSlot(day, slotIdx, selectedSub!, selectedFac!, selectedRoom!, selectedType);
              },
              child: const Text("SAVE"),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _checkConflicts(String day, int slotIdx, String fac, String room, String currentClass, bool isPractical) async {
    final doc = await FirebaseFirestore.instance.collection('timetables').doc('current').get();
    if (!doc.exists) return null;

    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    Map<String, dynamic> schedule = data['schedule'] as Map<String, dynamic>;
    int slotsToCheck = isPractical ? 2 : 1;

    for (int i = 0; i < slotsToCheck; i++) {
      int currentIdx = slotIdx + i;
      for (var className in schedule.keys) {
        if (className == currentClass) continue;
        var classDaySchedule = schedule[className][day] as List<dynamic>?;
        if (classDaySchedule == null || currentIdx >= classDaySchedule.length) continue;
        var cell = classDaySchedule[currentIdx];
        if (cell == null) continue;

        if (cell['type'] == 'Practical') {
          List<dynamic> batches = cell['batches'] ?? [];
          for (var b in batches) {
            if (b['fac'] == fac) return "Faculty $fac is busy with $className (Batch ${b['batch']}).";
            if (b['room'] == room) return "Room $room is occupied by $className (Batch ${b['batch']}).";
          }
        } else {
          if (cell['fac'] == fac) return "Faculty $fac is busy with $className.";
          if (cell['room'] == room) return "Room $room is occupied by $className.";
        }
      }
    }
    return null;
  }

  Future<void> _undoAction() async {
    if (_history.isEmpty) return;
    final previousSchedule = _history.removeLast();
    try {
      await FirebaseFirestore.instance.collection('timetables').doc('current').update({'schedule': previousSchedule});
      _notifyFacultyUpdate();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Action undone"), backgroundColor: Colors.blue));
        setState(() {});
      }
    } catch (e) {
      debugPrint("Error undoing: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('timetables').doc('current').snapshots(),
      builder: (context, snapshot) {
        Map<String, dynamic>? schedule;
        List<dynamic>? timeSlots;
        List<String> availableDays = [];

        if (snapshot.hasData && snapshot.data!.exists) {
          final data = snapshot.data!.data() as Map<String, dynamic>;
          final fullSchedule = data['schedule'] as Map<String, dynamic>?;
          timeSlots = data['timeSlots'] as List<dynamic>?;
          if (fullSchedule != null && fullSchedule[widget.className] != null) {
            schedule = fullSchedule[widget.className] as Map<String, dynamic>;
            availableDays = weekDaysSequence.where((day) => schedule!.containsKey(day)).toList();
          }
        }

        return Scaffold(
          appBar: AppBar(
            title: Text("${widget.className} Timetable", style: const TextStyle(fontWeight: FontWeight.bold)),
            actions: [
              if (schedule != null && timeSlots != null) ...[
                if (_isAdmin)
                  IconButton(
                    icon: const Icon(Icons.undo),
                    onPressed: _history.isEmpty ? null : _undoAction,
                    color: _history.isEmpty ? Colors.grey : Colors.blue,
                  ),
                IconButton(
                  icon: const Icon(Icons.download),
                  onPressed: () => _generatePdf(schedule!, timeSlots!, availableDays),
                ),
              ],
            ],
          ),
          body: snapshot.connectionState == ConnectionState.waiting
              ? const Center(child: CircularProgressIndicator())
              : (schedule == null || timeSlots == null)
                  ? _buildNoDataView("No schedule found.")
                  : InteractiveViewer(
                      constrained: false,
                      boundaryMargin: const EdgeInsets.all(20),
                      minScale: 0.1,
                      maxScale: 2.0,
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Table(
                          defaultColumnWidth: const FixedColumnWidth(180),
                          border: TableBorder.all(color: Colors.grey[400]!, width: 1.5),
                          children: [
                            TableRow(
                              decoration: BoxDecoration(color: primaryColor.withOpacity(0.15)),
                              children: [
                                const Padding(padding: EdgeInsets.all(15), child: Text("TIME", style: TextStyle(fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                                ...availableDays.map((day) => Padding(padding: const EdgeInsets.all(15), child: Text(day.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold), textAlign: TextAlign.center))).toList(),
                              ],
                            ),
                            ...List.generate(timeSlots?.length ?? 0, (slotIdx) {
                              final slotInfo = timeSlots![slotIdx] as Map<String, dynamic>;
                              final bool isBreak = slotInfo['type'] == 'break';
                              return TableRow(
                                children: [
                                  Container(
                                    height: 120,
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(color: Colors.grey[100]),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(slotInfo['start'] ?? "", style: const TextStyle(fontWeight: FontWeight.bold)),
                                        const Text("to", style: TextStyle(fontSize: 10, color: Colors.grey)),
                                        Text(slotInfo['end'] ?? "", style: const TextStyle(fontWeight: FontWeight.bold)),
                                      ],
                                    ),
                                  ),
                                  ...availableDays.map((day) {
                                    final List<dynamic> daySlots = schedule![day];
                                    final cell = daySlots[slotIdx];
                                    if (isBreak) return Container(height: 120, color: Colors.grey[200], alignment: Alignment.center, child: const Text("---"));

                                    return DragTarget<Map<String, dynamic>>(
                                      onWillAccept: (data) => _isAdmin && data != null && !isBreak,
                                      onAccept: (data) => _handleMove(fromDay: data['day'], fromIdx: data['slotIdx'], toDay: day, toIdx: slotIdx),
                                      builder: (context, candidateData, rejectedData) {
                                        Widget cellContent = _buildCellContent(cell, candidateData.isNotEmpty, primaryColor);
                                        if (_isAdmin && cell != null && cell['isContinuation'] != true) {
                                          return LongPressDraggable<Map<String, dynamic>>(
                                            data: {'day': day, 'slotIdx': slotIdx},
                                            feedback: Material(elevation: 10, child: SizedBox(width: 180, height: 120, child: cellContent)),
                                            childWhenDragging: Opacity(opacity: 0.3, child: cellContent),
                                            child: InkWell(onTap: () => _editSlot(day, slotIdx, cell), child: cellContent),
                                          );
                                        }
                                        return InkWell(
                                          onTap: _isAdmin ? () => _editSlot(day, slotIdx, cell) : null,
                                          child: cellContent,
                                        );
                                      },
                                    );
                                  }).toList(),
                                ],
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
        );
      },
    );
  }

  Widget _buildCellContent(Map<String, dynamic>? cell, bool isHovered, Color primaryColor) {
    if (cell == null) return Container(height: 120, alignment: Alignment.center, child: Text("FREE", style: TextStyle(color: Colors.grey[300])));

    final bool isPractical = cell['type'] == 'Practical';
    final List<dynamic> batches = (cell['batches'] as List<dynamic>? ?? []);
    final Color cellColor = _parseColor(cell['color'], isPractical ? const Color(0xFFFFF3E0) : const Color(0xFFE8EAF6));

    final bool isContinuation = cell['isContinuation'] == true;

    return Container(
      height: 120,
      margin: isPractical
          ? (isContinuation
              ? const EdgeInsets.only(left: 3, right: 3, bottom: 3)
              : const EdgeInsets.only(left: 3, right: 3, top: 3))
          : const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: cellColor,
        borderRadius: isPractical
            ? (isContinuation
                ? const BorderRadius.only(bottomLeft: Radius.circular(10), bottomRight: Radius.circular(10))
                : const BorderRadius.only(topLeft: Radius.circular(10), topRight: Radius.circular(10)))
            : BorderRadius.circular(10),
        border: isHovered ? Border.all(color: primaryColor, width: 2) : null,
      ),
      padding: const EdgeInsets.all(8),
      child: (isPractical)
          ? (batches.isNotEmpty)
              ? _buildBatchLayout(batches)
              : _buildLectureLayout(cell)
          : _buildLectureLayout(cell),
    );
  }

  Widget _buildBatchLayout(List<dynamic> batches) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: batches.map((b) => Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.black.withOpacity(0.1), width: 0.5))),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: Text("${b['batch']}: ${b['sub']}", style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis)),
            Text("${b['fac']} (${b['room']})", style: const TextStyle(fontSize: 9)),
          ],
        ),
      )).toList(),
    );
  }

  Widget _buildLectureLayout(Map<String, dynamic> cell) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(cell['sub'] ?? "", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
        const Divider(height: 10, thickness: 0.5),
        Text(cell['fac'] ?? "", style: const TextStyle(fontSize: 11), textAlign: TextAlign.center),
        Text("Room: ${cell['room'] ?? ""}", style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
      ],
    );
  }

  Color _parseColor(String? colorStr, Color defaultColor) {
    if (colorStr == null) return defaultColor;
    try {
      if (colorStr.startsWith('0x')) return Color(int.parse(colorStr.substring(2), radix: 16));
      return Color(int.parse(colorStr, radix: 16));
    } catch (e) {
      return defaultColor;
    }
  }

  Widget _buildNoDataView(String message) {
    return Center(child: Text(message));
  }
}

class LabTimetableDetailsPage extends StatefulWidget {
  final String labName;
  const LabTimetableDetailsPage({super.key, required this.labName});

  @override
  State<LabTimetableDetailsPage> createState() => _LabTimetableDetailsPageState();
}

class _LabTimetableDetailsPageState extends State<LabTimetableDetailsPage> {
  final List<String> weekDaysSequence = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
    super.dispose();
  }

  Future<void> _notifyFacultyUpdate() async {
    try {
      await NotificationService.sendBroadcastNotification(
        title: "Timetable Updated",
        body: "The timetable for Lab: ${widget.labName} has been modified. Please check the latest schedule.",
      );
    } catch (e) {
      debugPrint("Error notifying faculty: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('timetables').doc('current').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (!snapshot.hasData || !snapshot.data!.exists) return const Scaffold(body: Center(child: Text("No timetable found.")));

        final data = snapshot.data!.data() as Map<String, dynamic>;
        final fullSchedule = data['schedule'] as Map<String, dynamic>?;
        final timeSlots = data['timeSlots'] as List<dynamic>?;

        if (fullSchedule == null || timeSlots == null) return const Scaffold(body: Center(child: Text("Invalid schedule data.")));

        // Filter schedule to only show entries for this specific lab
        Map<String, Map<String, dynamic>> labSchedule = {}; // Day -> SlotIdx -> Data
        List<String> availableDays = [];

        for (var className in fullSchedule.keys) {
          final classDaySchedule = fullSchedule[className] as Map<String, dynamic>;
          for (var day in classDaySchedule.keys) {
            if (!availableDays.contains(day)) availableDays.add(day);
            final slots = classDaySchedule[day] as List<dynamic>;
            for (int i = 0; i < slots.length; i++) {
              final cell = slots[i];
              if (cell == null) continue;

              if (cell['type'] == 'Practical') {
                final batches = cell['batches'] as List<dynamic>? ?? [];
                for (var b in batches) {
                  if (b['room'] == widget.labName) {
                    labSchedule.putIfAbsent(day, () => {});
                    labSchedule[day]![i.toString()] = {
                      'sub': b['sub'],
                      'fac': b['fac'],
                      'class': className,
                      'batch': b['batch'],
                      'type': 'Practical',
                      'color': cell['color'],
                      'isContinuation': cell['isContinuation']
                    };
                  }
                }
              } else if (cell['room'] == widget.labName) {
                labSchedule.putIfAbsent(day, () => {});
                labSchedule[day]![i.toString()] = {
                  'sub': cell['sub'],
                  'fac': cell['fac'],
                  'class': className,
                  'type': 'Lecture',
                  'color': cell['color']
                };
              }
            }
          }
        }
        
        availableDays.sort((a, b) => weekDaysSequence.indexOf(a).compareTo(weekDaysSequence.indexOf(b)));

        return Scaffold(
          appBar: AppBar(title: Text("${widget.labName} Timetable", style: const TextStyle(fontWeight: FontWeight.bold))),
          body: InteractiveViewer(
            constrained: false,
            boundaryMargin: const EdgeInsets.all(20),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Table(
                defaultColumnWidth: const FixedColumnWidth(180),
                border: TableBorder.all(color: Colors.grey[400]!, width: 1.5),
                children: [
                  TableRow(
                    decoration: BoxDecoration(color: primaryColor.withOpacity(0.15)),
                    children: [
                      const Padding(padding: EdgeInsets.all(15), child: Text("TIME", style: TextStyle(fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                      ...availableDays.map((day) => Padding(padding: const EdgeInsets.all(15), child: Text(day.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold), textAlign: TextAlign.center))).toList(),
                    ],
                  ),
                  ...List.generate(timeSlots.length, (slotIdx) {
                    final slotInfo = timeSlots[slotIdx] as Map<String, dynamic>;
                    final bool isBreak = slotInfo['type'] == 'break';

                    return TableRow(
                      children: [
                        Container(
                          height: 120,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: Colors.grey[100]),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(slotInfo['start'] ?? "", style: const TextStyle(fontWeight: FontWeight.bold)),
                              const Text("to", style: TextStyle(fontSize: 10, color: Colors.grey)),
                              Text(slotInfo['end'] ?? "", style: const TextStyle(fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                        ...availableDays.map((day) {
                          if (isBreak) return Container(height: 120, color: Colors.grey[200], alignment: Alignment.center, child: const Text("---"));
                          
                          final cell = labSchedule[day]?[slotIdx.toString()];
                          if (cell == null) return Container(height: 120, alignment: Alignment.center, child: Text("FREE", style: TextStyle(color: Colors.grey[300])));

                          final bool isPractical = cell['type'] == 'Practical';
                          final bool isContinuation = cell['isContinuation'] == true;
                          final Color cellColor = _parseColor(cell['color'], isPractical ? const Color(0xFFFFF3E0) : const Color(0xFFE8EAF6));

                          return Container(
                            height: 120,
                            margin: isPractical
                                ? (isContinuation
                                    ? const EdgeInsets.only(left: 3, right: 3, bottom: 3)
                                    : const EdgeInsets.only(left: 3, right: 3, top: 3))
                                : const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: cellColor,
                              borderRadius: isPractical
                                  ? (isContinuation
                                      ? const BorderRadius.only(bottomLeft: Radius.circular(10), bottomRight: Radius.circular(10))
                                      : const BorderRadius.only(topLeft: Radius.circular(10), topRight: Radius.circular(10)))
                                  : BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(cell['sub'] ?? "", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
                                const Divider(height: 8, thickness: 0.5),
                                Text(cell['class'] ?? "", style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                                if (cell['batch'] != null) Text("Batch: ${cell['batch']}", style: const TextStyle(fontSize: 10)),
                                Text(cell['fac'] ?? "", style: const TextStyle(fontSize: 10), textAlign: TextAlign.center),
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
        );
      },
    );
  }

  Color _parseColor(String? colorStr, Color defaultColor) {
    if (colorStr == null) return defaultColor;
    try {
      if (colorStr.startsWith('0x')) return Color(int.parse(colorStr.substring(2), radix: 16));
      return Color(int.parse(colorStr, radix: 16));
    } catch (e) {
      return defaultColor;
    }
  }
}
