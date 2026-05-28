import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ManageSubjectsPage extends StatefulWidget {
  const ManageSubjectsPage({super.key});

  @override
  State<ManageSubjectsPage> createState() => _ManageSubjectsPageState();
}

class _ManageSubjectsPageState extends State<ManageSubjectsPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  String searchQuery = "";
  String selectedYearCategory = "All"; // All, FE, SE, TE, BE
  bool isSearching = false;
  final TextEditingController searchController = TextEditingController();

  void _showSubjectDialog([DocumentSnapshot? doc]) {
    final bool isEditing = doc != null;
    final Map<String, dynamic>? data = doc?.data() as Map<String, dynamic>?;

    String oldName = data?['name'] ?? "";
    final nameController = TextEditingController(text: oldName);
    final codeController = TextEditingController(text: data?['code'] ?? "");
    final weeklyLecturesController = TextEditingController(text: (data?['weeklyLectures'] ?? "4").toString());
    String selectedClass = data?['class'] ?? "FE";
    String selectedSemester = data?['semester'] ?? "Semester 1";
    String selectedType = data?['type'] ?? "Lecture";
    int priority = data?['priority'] ?? 4; // Default to None

    final Map<String, List<String>> semesterMap = {
      'FE': ['Semester 1', 'Semester 2'],
      'SE': ['Semester 3', 'Semester 4'],
      'TE': ['Semester 5', 'Semester 6'],
      'BE': ['Semester 7', 'Semester 8'],
    };

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(isEditing ? "Edit Subject" : "Add New Subject"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: "Subject Name", prefixIcon: Icon(Icons.book)),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: codeController,
                  decoration: const InputDecoration(labelText: "Subject Code", prefixIcon: Icon(Icons.code)),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: weeklyLecturesController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: "Lectures Per Week", prefixIcon: Icon(Icons.repeat)),
                ),
                const SizedBox(height: 15),
                DropdownButtonFormField<String>(
                  value: selectedType,
                  decoration: const InputDecoration(labelText: "Subject Type", prefixIcon: Icon(Icons.category)),
                  items: ['Lecture', 'Practical'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (value) => setDialogState(() => selectedType = value!),
                ),
                const SizedBox(height: 15),
                DropdownButtonFormField<int>(
                  value: priority,
                  decoration: const InputDecoration(labelText: "Priority", prefixIcon: Icon(Icons.priority_high)),
                  items: [1, 2, 3, 4].map((p) => DropdownMenuItem(value: p, child: Text(
                    p == 1 ? "High (Morning)" : 
                    p == 2 ? "Medium" : 
                    p == 3 ? "Low" : "None (Flexible Timing)"
                  ))).toList(),
                  onChanged: (value) => setDialogState(() => priority = value!),
                ),
                const SizedBox(height: 15),
                DropdownButtonFormField<String>(
                  value: selectedClass,
                  decoration: const InputDecoration(labelText: "Class", prefixIcon: Icon(Icons.school)),
                  items: ['FE', 'SE', 'TE', 'BE'].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (value) {
                    setDialogState(() {
                      selectedClass = value!;
                      selectedSemester = semesterMap[selectedClass]![0];
                    });
                  },
                ),
                const SizedBox(height: 15),
                DropdownButtonFormField<String>(
                  value: selectedSemester,
                  decoration: const InputDecoration(labelText: "Semester", prefixIcon: Icon(Icons.calendar_view_day)),
                  items: semesterMap[selectedClass]!.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                  onChanged: (value) => setDialogState(() => selectedSemester = value!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
            ElevatedButton(
              onPressed: () async {
                final subjectData = {
                  "name": nameController.text.trim(),
                  "code": codeController.text.trim(),
                  "class": selectedClass,
                  "semester": selectedSemester,
                  "type": selectedType,
                  "weeklyLectures": int.tryParse(weeklyLecturesController.text) ?? 4,
                  "priority": priority,
                };

                if (isEditing) {
                  await _firestore.collection('subjects').doc(doc.id).update(subjectData);
                  if (oldName.isNotEmpty && oldName != nameController.text.trim()) {
                    await _cascadeSubjectNameUpdate(oldName, nameController.text.trim());
                  }
                } else {
                  await _firestore.collection('subjects').add(subjectData);
                }
                if (mounted) Navigator.pop(context);
              },
              child: const Text("SAVE"),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _cascadeSubjectNameUpdate(String oldName, String newName) async {
    try {
      // Update in timetables
      final ttDoc = await _firestore.collection('timetables').doc('current').get();
      if (ttDoc.exists) {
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
                  if (batch['sub'] == oldName) {
                    batch['sub'] = newName;
                    changed = true;
                  }
                }
              } else if (cell['sub'] == oldName) {
                cell['sub'] = newName;
                changed = true;
              }
            }
          });
        });

        if (changed) {
          await _firestore.collection('timetables').doc('current').update({'schedule': schedule});
        }
      }

      // Update in users (teachableSubjects)
      final usersSnapshot = await _firestore.collection('users').where('role', isEqualTo: 'Faculty').get();
      for (var userDoc in usersSnapshot.docs) {
        List<dynamic> teachable = userDoc.data()['teachableSubjects'] ?? [];
        if (teachable.contains(oldName)) {
          List<String> updatedTeachable = teachable.map((s) => s == oldName ? newName : s as String).toList();
          await userDoc.reference.update({'teachableSubjects': updatedTeachable});
        }
      }

      // Update in rooms (associated subjects for Labs)
      final roomsSnapshot = await _firestore.collection('rooms').where('type', isEqualTo: 'Lab').get();
      for (var roomDoc in roomsSnapshot.docs) {
        List<dynamic> supportedSubjects = roomDoc.data()['subjects'] ?? [];
        if (supportedSubjects.contains(oldName)) {
          List<String> updatedSubjects = supportedSubjects.map((s) => s == oldName ? newName : s as String).toList();
          await roomDoc.reference.update({'subjects': updatedSubjects});
        }
      }
    } catch (e) {
      debugPrint("Error cascading subject name update: $e");
    }
  }

  void _deleteSubject(String id) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Delete Subject"),
        content: const Text("Are you sure you want to delete this subject?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
          TextButton(
            onPressed: () async {
              await _firestore.collection('subjects').doc(id).delete();
              if (mounted) Navigator.pop(context);
            },
            child: const Text("DELETE", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: isSearching 
          ? TextField(
              controller: searchController,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: "Search subject...",
                border: InputBorder.none,
                hintStyle: TextStyle(color: Colors.white70),
              ),
              style: const TextStyle(color: Colors.white, fontSize: 18),
              onChanged: (value) {
                setState(() {
                  searchQuery = value.toLowerCase();
                });
              },
            )
          : const Text("Manage Subjects", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(isSearching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                if (isSearching) {
                  isSearching = false;
                  searchQuery = "";
                  searchController.clear();
                } else {
                  isSearching = true;
                }
              });
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Year Category Selector
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            height: 60,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: ["All", "FE", "SE", "TE", "BE"].map((year) {
                bool isSelected = selectedYearCategory == year;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: ChoiceChip(
                    label: Text(year),
                    selected: isSelected,
                    onSelected: (selected) {
                      setState(() {
                        selectedYearCategory = year;
                      });
                    },
                    selectedColor: primaryColor,
                    labelStyle: TextStyle(
                      color: isSelected ? Colors.white : Colors.black,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _firestore.collection('subjects').snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) return const Center(child: Text("Error loading subjects"));
                if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

                var docs = snapshot.data!.docs;

                // Filter based on Search Query and Year Category
                var filteredDocs = docs.where((doc) {
                  var data = doc.data() as Map<String, dynamic>;
                  String name = (data['name'] ?? "").toString().toLowerCase();
                  String code = (data['code'] ?? "").toString().toLowerCase();
                  String year = data['class'] ?? "";

                  bool matchesSearch = name.contains(searchQuery) || code.contains(searchQuery);
                  bool matchesYear = selectedYearCategory == "All" || year == selectedYearCategory;

                  return matchesSearch && matchesYear;
                }).toList();

                if (filteredDocs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.search_off, size: 80, color: Colors.grey[300]),
                        const SizedBox(height: 10),
                        Text(
                          searchQuery.isEmpty ? "No subjects found for $selectedYearCategory" : "No results for '$searchQuery'",
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(15),
                  itemCount: filteredDocs.length,
                  itemBuilder: (context, index) {
                    final doc = filteredDocs[index];
                    final s = doc.data() as Map<String, dynamic>;
                    bool isPractical = s['type'] == 'Practical';
                    int priority = s['priority'] ?? 4;
                    String priorityText = priority == 4 ? "None" : "P$priority";

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: (isPractical ? Colors.orange : primaryColor).withOpacity(0.1),
                          child: Icon(
                            isPractical ? Icons.science : Icons.book,
                            size: 20,
                            color: isPractical ? Colors.orange : primaryColor,
                          ),
                        ),
                        title: Text(s['name'] ?? "No Name", style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text("Code: ${s['code']} | ${s['class']} | ${s['weeklyLectures']} / wk | $priorityText"),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(icon: const Icon(Icons.edit, color: Colors.blue, size: 20), onPressed: () => _showSubjectDialog(doc)),
                            IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20), onPressed: () => _deleteSubject(doc.id)),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showSubjectDialog(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
