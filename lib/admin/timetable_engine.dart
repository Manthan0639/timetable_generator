import 'dart:math';

class TimetableEngine {
  final List<dynamic> faculty;
  final List<dynamic> rooms;
  final List<dynamic> subjects;
  final List<String> targetClasses;
  final Map<String, dynamic> config;

  TimetableEngine({
    required this.faculty,
    required this.rooms,
    required this.subjects,
    required this.targetClasses,
    required this.config,
  });

  Future<Map<String, dynamic>> generateAI() async {
    return await generate();
  }

  // New occupancy trackers
  final Map<String, Map<String, Set<int>>> _facultyOccupancy = {}; // day -> facultyName -> Set of slotIndices
  final Map<String, Map<String, Set<int>>> _roomOccupancy = {};    // day -> roomName -> Set of slotIndices

  // Helper to find a faculty for a subject
  String _getFacultyForSubject(String subjectName, String day, int slotIdx, {int numSlots = 1}) {
    var eligibleFaculty = faculty.where((f) {
      String name = f['fullName'] ?? "";
      // Check if occupied in any of the requested slots
      for (int i = 0; i < numSlots; i++) {
        if (_facultyOccupancy[day]?[name]?.contains(slotIdx + i) ?? false) return false;
      }
      
      List<dynamic> teachable = f['teachableSubjects'] ?? [];
      return teachable.any((s) => s.toString().toLowerCase().trim() == subjectName.toLowerCase().trim());
    }).toList();

    if (eligibleFaculty.isNotEmpty) {
      eligibleFaculty.shuffle();
      String selectedName = eligibleFaculty.first['fullName'] ?? "Staff TBD";
      _markFacultyOccupied(selectedName, day, slotIdx, numSlots: numSlots);
      return selectedName;
    }
    return "Staff TBD";
  }

  void _markFacultyOccupied(String facultyName, String day, int slotIdx, {int numSlots = 1}) {
    if (facultyName == "Staff TBD" || facultyName == "Project Guide" || facultyName == "N/A") {
      // Even if it's a placeholder, if we want to limit concurrent "Staff TBD", we could track it.
      // But usually placeholders mean "we don't care about conflict yet".
      // However, "Project Guide" for BE should be tracked if we want to avoid other classes 
      // using the same placeholder name as if it were a real person.
      if (facultyName != "Project Guide") return;
    }
    _facultyOccupancy.putIfAbsent(day, () => {});
    _facultyOccupancy[day]!.putIfAbsent(facultyName, () => {});
    for (int i = 0; i < numSlots; i++) {
      _facultyOccupancy[day]![facultyName]!.add(slotIdx + i);
    }
  }

  void _markRoomOccupied(String roomName, String day, int slotIdx, {int numSlots = 1}) {
    if (roomName == "Room TBD" || roomName == "Classroom") return;
    // We now track "Project Lab" because BE uses it extensively.
    _roomOccupancy.putIfAbsent(day, () => {});
    _roomOccupancy[day]!.putIfAbsent(roomName, () => {});
    for (int i = 0; i < numSlots; i++) {
      _roomOccupancy[day]![roomName]!.add(slotIdx + i);
    }
  }

  bool _isRoomOccupied(String roomName, String day, int slotIdx, {int numSlots = 1}) {
    if (roomName == "Room TBD" || roomName == "Classroom") return false;
    for (int i = 0; i < numSlots; i++) {
      if (_roomOccupancy[day]?[roomName]?.contains(slotIdx + i) ?? false) return true;
    }
    return false;
  }

  // Helper to find a lab for a subject
  String _getLabForSubject(String subjectName, String day, int slotIdx, {int numSlots = 1, Set<String>? excludeLabs}) {
    var eligibleLabs = rooms.where((r) {
      if (r['type'] != 'Lab') return false;
      String name = r['name'] ?? "";
      
      // EXCLUSION check: Don't use a lab already picked for a different batch in THIS same class & slot
      if (excludeLabs != null && excludeLabs.contains(name)) return false;
      
      // GLOBAL check: Don't use a lab already occupied by ANOTHER class in this slot
      if (_isRoomOccupied(name, day, slotIdx, numSlots: numSlots)) return false;

      List<dynamic> supportedSubjects = r['subjects'] ?? [];
      return supportedSubjects.any((s) => s.toString().toLowerCase().trim() == subjectName.toLowerCase().trim());
    }).toList();

    if (eligibleLabs.isNotEmpty) {
      eligibleLabs.shuffle();
      String selectedName = eligibleLabs.first['name'] ?? "Lab TBD";
      _markRoomOccupied(selectedName, day, slotIdx, numSlots: numSlots);
      return selectedName;
    }
    
    // Fallback: If no specific lab found, try to find ANY lab as a backup
    var anyLab = rooms.where((r) {
      if (r['type'] != 'Lab') return false;
      String name = r['name'] ?? "";
      if (excludeLabs != null && excludeLabs.contains(name)) return false;
      if (_isRoomOccupied(name, day, slotIdx, numSlots: numSlots)) return false;
      return true;
    }).toList();

    if (anyLab.isNotEmpty) {
      anyLab.shuffle();
      String selectedName = anyLab.first['name'] ?? "Lab TBD";
      _markRoomOccupied(selectedName, day, slotIdx, numSlots: numSlots);
      return selectedName;
    }
    
    return "Lab TBD";
  }

  // Helper to find a classroom for a class (Div A, B, etc.)
  String _getClassroomForClass(String className, String day, int slotIdx) {
    final matches = rooms.where((r) {
      if (r['type'] != 'Classroom') return false;
      String name = r['name'] ?? "";
      if (_roomOccupancy[day]?[name]?.contains(slotIdx) ?? false) return false;
      return true;
    }).toList();

    if (matches.isNotEmpty) {
      matches.shuffle();
      String selectedName = matches.first['name'] ?? "Room TBD";
      _markRoomOccupied(selectedName, day, slotIdx);
      return selectedName;
    }
    return "Room TBD";
  }

  Future<Map<String, dynamic>> generate() async {
    // Reset occupancy for each generation
    _facultyOccupancy.clear();
    _roomOccupancy.clear();
    List<String> configDays = List<String>.from(config['workingDays'] ?? ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']);
    List<Map<String, dynamic>> timeSlots = _calculateTimeSlots();
    Map<String, Map<String, List<Map<String, dynamic>?>>> classSchedules = {};
    Map<String, List<String>> reports = {};
    final random = Random();

    // Sort classes to process BE first
    List<String> sortedClasses = List.from(targetClasses);
    sortedClasses.sort((a, b) {
      bool aIsBE = a.toUpperCase().contains('BE');
      bool bIsBE = b.toUpperCase().contains('BE');
      if (aIsBE && !bIsBE) return -1;
      if (!aIsBE && bIsBE) return 1;
      return 0;
    });

    for (String className in sortedClasses) {
      classSchedules[className] = {};
      reports[className] = [];
      String searchKey = className.split('-')[0].trim().toUpperCase();
      bool isBE = className.toUpperCase().contains('BE');

      // Shuffle days for this specific class to vary where practicals/lectures fall
      List<String> days = List.from(configDays)..shuffle(random);

      // Initialize Grid
      for (String day in configDays) {
        classSchedules[className]![day] = List<Map<String, dynamic>?>.filled(timeSlots.length, null);
        
        // Special Rule: Monday and Saturday for BE are Project Days
        if (isBE && (day == 'Mon' || day == 'Sat')) {
          for (int i = 0; i < timeSlots.length; i++) {
            if (timeSlots[i]['type'] == 'lecture') {
              classSchedules[className]![day]![i] = {
                "sub": "Major Project",
                "fac": "Project Guide",
                "room": "Project Lab",
                "type": "Practical",
                "color": "0xFFF3E5F5"
              };
              // FIX: Mark these as occupied so other classes don't overlap in Project Lab
              _markRoomOccupied("Project Lab", day, i);
              _markFacultyOccupied("Project Guide", day, i);
            }
          }
        }

        for (int i = 0; i < timeSlots.length; i++) {
          if (timeSlots[i]['type'] == 'break') {
            classSchedules[className]![day]![i] = {
              "sub": timeSlots[i]['name'],
              "type": "Break",
              "color": "0xFFEEEEEE"
            };
          }
        }
      }

      // Filter Subjects
      final classSubs = subjects.where((s) {
        String sClass = (s['class']?.toString() ?? "").toUpperCase();
        return searchKey.contains(sClass) || sClass.contains(searchKey);
      }).toList();

      List<Map<String, dynamic>> practicalSubs = [];
      Map<String, int> lectureCounts = {};
      
      for (var s in classSubs) {
        String type = (s['type']?.toString() ?? "").toLowerCase();
        int count = s['weeklyLectures'] ?? 1;
        if (type.contains('prac') || type.contains('lab')) {
          practicalSubs.add(s);
        } else {
          lectureCounts[s['name']] = count;
        }
      }
      
      // Shuffle subjects
      practicalSubs.shuffle(random);

        // 1. Place Practicals (2-hour blocks)
      int numBatches = config['practicalBatches'] ?? 4;
      int numPracticalSlots = practicalSubs.isEmpty ? 0 : (practicalSubs.length > numBatches ? practicalSubs.length : numBatches);
      int practicalsPlaced = 0;
      int totalLecturesNeeded = lectureCounts.values.fold(0, (sum, count) => sum + count);
      int avgLecturesPerDay = (totalLecturesNeeded / configDays.length).ceil();

      for (String day in days) {
        if (practicalsPlaced >= numPracticalSlots) break;
        
        // Don't place practicals on project days
        if (isBE && (day == 'Mon' || day == 'Sat')) continue;
        
        List<int> possibleStarts = [];
        for (int i = 0; i < timeSlots.length - 1; i++) {
          if (timeSlots[i]['type'] == 'lecture' && 
              timeSlots[i+1]['type'] == 'lecture' &&
              classSchedules[className]![day]![i] == null && 
              classSchedules[className]![day]![i+1] == null) {
            
            // Improvement: Check if at least some labs are free globally
            int freeLabs = rooms.where((r) => r['type'] == 'Lab' && !_isRoomOccupied(r['name'], day, i, numSlots: 2)).length;
            if (freeLabs > 0 || isBE) { // BE often uses Project Lab which might have different constraints
               possibleStarts.add(i);
            }
          }
        }

        if (possibleStarts.isEmpty) continue;

        // Sort possible starts to prefer slots with fewer concurrent practicals (staggering)
        possibleStarts.sort((a, b) {
          int countA = 0;
          int countB = 0;
          for (var otherClass in classSchedules.keys) {
            if (classSchedules[otherClass]?[day]?[a]?['type'] == 'Practical') countA++;
            if (classSchedules[otherClass]?[day]?[b]?['type'] == 'Practical') countB++;
          }
          return countA.compareTo(countB);
        });

        int selectedStartIdx = -1;
        for (int ps in possibleStarts) {
          int slotsBefore = 0;
          for (int k = 0; k < ps; k++) {
            if (timeSlots[k]['type'] == 'lecture' && classSchedules[className]![day]![k] == null) {
              slotsBefore++;
            }
          }

          if (slotsBefore <= avgLecturesPerDay + random.nextInt(2)) {
            selectedStartIdx = ps;
            break;
          }
        }

        if (selectedStartIdx == -1) selectedStartIdx = possibleStarts.first;

        _placeBatchPractical(classSchedules[className]![day]!, day, selectedStartIdx, practicalSubs, numBatches, practicalsPlaced, isBE);
        practicalsPlaced++;
      }

      // 2. Place Lectures - Balanced Distribution
      Map<String, Set<String>> daySubjectsUsed = {};
      for (String day in configDays) daySubjectsUsed[day] = {};

      int totalLecturesToPlace = lectureCounts.values.fold(0, (sum, count) => sum + count);
      bool progress = true;

      while (totalLecturesToPlace > 0 && progress) {
        progress = false;

        List<String> sortedDays = List.from(configDays)..shuffle(random);
        sortedDays.sort((a, b) {
          int countA = classSchedules[className]![a]!.where((s) => s != null && s['type'] == 'Lecture').length;
          int countB = classSchedules[className]![b]!.where((s) => s != null && s['type'] == 'Lecture').length;
          return countA.compareTo(countB);
        });

        for (String day in sortedDays) {
          int targetSlot = -1;
          for (int i = 0; i < timeSlots.length; i++) {
            if (classSchedules[className]![day]![i] == null && timeSlots[i]['type'] == 'lecture') {
              targetSlot = i;
              break;
            }
          }

          if (targetSlot != -1) {
            var entries = lectureCounts.entries
                .where((e) => e.value > 0 && !daySubjectsUsed[day]!.contains(e.key))
                .toList();

            if (entries.isNotEmpty) {
              entries.shuffle(random);
              
              String? selectedSub;
              String? selectedFac;
              String? selectedRoom;

              for(var entry in entries) {
                String sub = entry.key;
                String fac = _getFacultyForSubject(sub, day, targetSlot);
                if (fac != "Staff TBD") {
                  String room = _getClassroomForClass(className, day, targetSlot);
                  if (room != "Room TBD") {
                    selectedSub = sub;
                    selectedFac = fac;
                    selectedRoom = room;
                    break;
                  } else {
                    // Backtrack faculty if room not found
                    _facultyOccupancy[day]?[fac]?.remove(targetSlot);
                  }
                }
              }

              // Fallback if no free faculty/room found for preferred subjects
              if (selectedSub == null) {
                selectedSub = entries.first.key;
                selectedFac = _getFacultyForSubject(selectedSub, day, targetSlot); // Might be TBD
                selectedRoom = _getClassroomForClass(className, day, targetSlot); // Might be TBD
              }

              classSchedules[className]![day]![targetSlot] = {
                "sub": selectedSub,
                "fac": selectedFac,
                "room": selectedRoom,
                "type": "Lecture",
                "color": "0xFFE3F2FD"
              };
              lectureCounts[selectedSub!] = lectureCounts[selectedSub]! - 1;
              daySubjectsUsed[day]!.add(selectedSub);
              totalLecturesToPlace--;
              progress = true;
              break;
            }
          }
        }
      }

      // Final pass: Fill remaining gaps with Extra/TBD
      for (String day in configDays) {
        int lastOccupiedIdx = -1;
        for (int i = timeSlots.length - 1; i >= 0; i--) {
          if (classSchedules[className]![day]![i] != null) {
            lastOccupiedIdx = i;
            break;
          }
        }
        for (int i = 0; i < lastOccupiedIdx; i++) {
          if (classSchedules[className]![day]![i] == null && timeSlots[i]['type'] == 'lecture') {
            String room = _getClassroomForClass(className, day, i);
            classSchedules[className]![day]![i] = {
              "sub": "Extra/TBD",
              "fac": "Staff TBD",
              "room": room,
              "type": "Lecture",
              "color": "0xFFF5F5F5"
            };
          }
        }
      }
    }

    return {
      'schedule': classSchedules,
      'timeSlots': timeSlots,
      'reports': reports,
    };
  }

  void _placeBatchPractical(List<Map<String, dynamic>?> daySchedule, String day, int i, List<Map<String, dynamic>> practicalSubs, int numBatches, int dayOffset, bool isBE) {
    if (practicalSubs.isEmpty) return;
    
    List<Map<String, dynamic>> batches = [];
    Set<String> labsUsedInCurrentClassSlot = {};

    int rotationSize = (practicalSubs.length > numBatches) ? practicalSubs.length : numBatches;

    for (int b = 0; b < numBatches; b++) {
      int logicalIdx = (b + dayOffset) % rotationSize;
      
      if (logicalIdx < practicalSubs.length) {
        String subName = practicalSubs[logicalIdx]['name'];
        
        String selectedLab = _getLabForSubject(subName, day, i, numSlots: 2, excludeLabs: labsUsedInCurrentClassSlot);
        if (selectedLab != "Lab TBD") {
           labsUsedInCurrentClassSlot.add(selectedLab);
        }

        String selectedFac = _getFacultyForSubject(subName, day, i, numSlots: 2);

        batches.add({
          "batch": "B${b + 1}", // Changed S to B for Batch
          "sub": subName,
          "fac": selectedFac,
          "room": selectedLab
        });
      } else {
        batches.add({
          "batch": "B${b + 1}",
          "sub": isBE ? "Major Project" : "Self-Study",
          "fac": isBE ? "Project Guide" : "N/A",
          "room": "Classroom"
        });
      }
    }

    var cell = {
      "type": "Practical", 
      "isStart": true, 
      "batches": batches, 
      "color": "0xFFFFF3E0", 
      "sub": "Practicals"
    };
    daySchedule[i] = cell;
    daySchedule[i+1] = {...cell, "isStart": false, "isContinuation": true};
  }

  List<Map<String, dynamic>> _calculateTimeSlots() {
    List<Map<String, dynamic>> slots = [];
    try {
      final startStr = config['startTime']?.toString() ?? "09:00";
      final endStr = config['endTime']?.toString() ?? "17:00";
      final lectureDur = int.tryParse(config['lectureDuration']?.toString() ?? "60") ?? 60;
      final List<dynamic> breaks = config['breaks'] ?? [];

      int h = int.parse(startStr.split(':')[0]);
      int m = int.parse(startStr.split(':')[1]);
      int currentMin = h * 60 + m;

      int eh = int.parse(endStr.split(':')[0]);
      int em = int.parse(endStr.split(':')[1]);
      int endMin = eh * 60 + em;

      while (currentMin < endMin) {
        String timeStr = "${(currentMin ~/ 60).toString().padLeft(2, '0')}:${(currentMin % 60).toString().padLeft(2, '0')}";
        
        final matches = breaks.where((bk) => bk['start'].toString() == timeStr);
        final b = matches.isEmpty ? null : matches.first;

        if (b != null) {
          slots.add({"type": "break", "name": b['name'], "start": b['start'], "end": b['end']});
          int bh = int.parse(b['end'].toString().split(':')[0]);
          int bm = int.parse(b['end'].toString().split(':')[1]);
          currentMin = bh * 60 + bm;
        } else {
          int nextMin = currentMin + lectureDur;
          if (nextMin > endMin) nextMin = endMin;
          String nextStr = "${(nextMin ~/ 60).toString().padLeft(2, '0')}:${(nextMin % 60).toString().padLeft(2, '0')}";
          slots.add({"type": "lecture", "start": timeStr, "end": nextStr});
          currentMin = nextMin;
        }
        if (slots.length > 50) break;
      }
    } catch (e) {
      return [
        {"type": "lecture", "start": "09:00", "end": "10:00"},
        {"type": "lecture", "start": "10:00", "end": "11:00"},
        {"type": "break", "name": "Short Break", "start": "11:00", "end": "11:15"},
        {"type": "lecture", "start": "11:15", "end": "12:15"},
        {"type": "lecture", "start": "12:15", "end": "13:15"},
        {"type": "break", "name": "Lunch Break", "start": "13:15", "end": "14:00"},
        {"type": "lecture", "start": "14:00", "end": "15:00"},
        {"type": "lecture", "start": "15:00", "end": "16:00"},
        {"type": "lecture", "start": "16:00", "end": "17:00"},
      ];
    }
    return slots;
  }
}
