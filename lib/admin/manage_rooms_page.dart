import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ManageRoomsPage extends StatefulWidget {
  const ManageRoomsPage({super.key});

  @override
  State<ManageRoomsPage> createState() => _ManageRoomsPageState();
}

class _ManageRoomsPageState extends State<ManageRoomsPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  void _showRoomDialog([DocumentSnapshot? doc]) {
    final bool isEditing = doc != null;
    final Map<String, dynamic>? data = doc?.data() as Map<String, dynamic>?;

    final nameController = TextEditingController(text: data?['name'] ?? "");
    final capacityController = TextEditingController(text: data?['capacity'] ?? "");
    String selectedType = data?['type'] ?? "Classroom";
    List<String> selectedSubjects = List<String>.from(data?['subjects'] ?? []);

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Text(isEditing ? "Edit Room" : "Add New Room"),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: "Room Name / Number",
                        prefixIcon: Icon(Icons.meeting_room_outlined),
                        hintText: "e.g. C101 or Lab 3",
                      ),
                    ),
                    const SizedBox(height: 15),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: selectedType,
                      decoration: const InputDecoration(
                        labelText: "Room Type",
                        prefixIcon: Icon(Icons.category_outlined),
                      ),
                      items: ["Classroom", "Lab"]
                          .map((type) => DropdownMenuItem<String>(value: type, child: Text(type)))
                          .toList(),
                      onChanged: (value) {
                        setDialogState(() {
                          selectedType = value!;
                          if (selectedType == "Classroom") {
                            selectedSubjects = [];
                          }
                        });
                      },
                    ),
                    if (selectedType == "Lab") ...[
                      const SizedBox(height: 20),
                      const Text(
                        "Associated Practical Subjects",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                      StreamBuilder<QuerySnapshot>(
                        stream: _firestore.collection('subjects').where('type', isEqualTo: 'Practical').snapshots(),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState == ConnectionState.waiting) {
                            return const Center(child: LinearProgressIndicator());
                          }
                          
                          var subjectDocs = snapshot.data?.docs ?? [];
                          
                          if (subjectDocs.isEmpty) {
                            return const Padding(
                              padding: EdgeInsets.only(top: 8.0),
                              child: Text("No Practical subjects found. Add them in Manage Subjects first.", style: TextStyle(color: Colors.red, fontSize: 12)),
                            );
                          }

                          return Wrap(
                            spacing: 8.0,
                            runSpacing: 4.0,
                            children: subjectDocs.map((sDoc) {
                              final sData = sDoc.data() as Map<String, dynamic>;
                              final String sName = sData['name'] ?? "Unknown";
                              final bool isSelected = selectedSubjects.contains(sName);
                              
                              return FilterChip(
                                label: Text(sName, style: const TextStyle(fontSize: 12)),
                                selected: isSelected,
                                selectedColor: Colors.orange.withOpacity(0.3),
                                onSelected: (bool selected) {
                                  setDialogState(() {
                                    if (selected) {
                                      selectedSubjects.add(sName);
                                    } else {
                                      selectedSubjects.remove(sName);
                                    }
                                  });
                                },
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 15),
                    TextField(
                      controller: capacityController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: "Capacity",
                        prefixIcon: Icon(Icons.people_outline),
                        hintText: "Number of students",
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("CANCEL"),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (nameController.text.isNotEmpty && capacityController.text.isNotEmpty) {
                      if (selectedType == "Lab" && selectedSubjects.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("Please select at least one practical subject for the Lab")),
                        );
                        return;
                      }

                      final roomData = {
                        "name": nameController.text.trim(),
                        "type": selectedType,
                        "capacity": capacityController.text.trim(),
                        "subjects": selectedSubjects,
                      };

                      if (isEditing) {
                        final String oldName = data?['name'] ?? "";
                        final String newName = nameController.text.trim();

                        await _firestore.collection('rooms').doc(doc.id).update(roomData);

                        if (oldName.isNotEmpty && oldName != newName) {
                          await _cascadeRoomNameUpdate(oldName, newName);
                        }
                      } else {
                        await _firestore.collection('rooms').add(roomData);
                      }
                      if (mounted) Navigator.pop(context);
                    }
                  },
                  child: const Text("SAVE"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _confirmDelete(String id) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Delete Room"),
        content: const Text("Are you sure you want to delete this room?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("CANCEL"),
          ),
          TextButton(
            onPressed: () async {
              await _firestore.collection('rooms').doc(id).delete();
              if (mounted) Navigator.pop(context);
            },
            child: const Text("DELETE", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Future<void> _cascadeRoomNameUpdate(String oldName, String newName) async {
    try {
      final timetableRef = _firestore.collection('timetables').doc('current');
      final timetableDoc = await timetableRef.get();

      if (!timetableDoc.exists) return;

      Map<String, dynamic> timetableData = timetableDoc.data() as Map<String, dynamic>;
      if (!timetableData.containsKey('schedule')) return;

      Map<String, dynamic> schedule = Map<String, dynamic>.from(timetableData['schedule']);
      bool hasChanges = false;

      schedule.forEach((className, days) {
        if (days is Map) {
          days.forEach((day, slots) {
            if (slots is List) {
              for (var cell in slots) {
                if (cell == null) continue;

                if (cell['room'] == oldName) {
                  cell['room'] = newName;
                  hasChanges = true;
                }

                if (cell['type'] == 'Practical' && cell.containsKey('batches')) {
                  List<dynamic> batches = List<dynamic>.from(cell['batches']);
                  for (var batch in batches) {
                    if (batch is Map && batch['room'] == oldName) {
                      batch['room'] = newName;
                      hasChanges = true;
                    }
                  }
                  cell['batches'] = batches;
                }
              }
            }
          });
        }
      });

      if (hasChanges) {
        await timetableRef.update({'schedule': schedule});
      }
    } catch (e) {
      debugPrint("Error cascading room name update: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Manage Rooms", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _firestore.collection('rooms').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text("Error loading rooms"));
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

          final docs = snapshot.data!.docs;

          if (docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.meeting_room_outlined, size: 80, color: Colors.grey[300]),
                  const SizedBox(height: 10),
                  const Text("No rooms added yet", style: TextStyle(color: Colors.grey)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(15),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              final room = doc.data() as Map<String, dynamic>;
              final List<String> subjects = List<String>.from(room['subjects'] ?? []);

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                elevation: 2,
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: room['type'] == "Classroom"
                        ? Colors.blue.withOpacity(0.1)
                        : Colors.orange.withOpacity(0.1),
                    child: Icon(
                      room['type'] == "Classroom" ? Icons.school_outlined : Icons.biotech_outlined,
                      color: room['type'] == "Classroom" ? Colors.blue : Colors.orange,
                    ),
                  ),
                  title: Text(
                    room['name'] ?? "Unknown",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("Type: ${room['type']} | Cap: ${room['capacity']}"),
                      if (room['type'] == "Lab" && subjects.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: Text(
                            "Subjects: ${subjects.join(', ')}",
                            style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                          ),
                        ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.blue, size: 20),
                        onPressed: () => _showRoomDialog(doc),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                        onPressed: () => _confirmDelete(doc.id),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        }
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showRoomDialog(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
