import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ManageClassesPage extends StatefulWidget {
  const ManageClassesPage({super.key});

  @override
  State<ManageClassesPage> createState() => _ManageClassesPageState();
}

class _ManageClassesPageState extends State<ManageClassesPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  void _showClassDialog([DocumentSnapshot? doc]) {
    final bool isEditing = doc != null;
    String selectedYear = isEditing ? (doc.data() as Map<String, dynamic>)['year'] ?? "FE" : "FE";
    final divisionController = TextEditingController(text: isEditing ? (doc.data() as Map<String, dynamic>)['division'] ?? "" : "");
    final strengthController = TextEditingController(text: isEditing ? (doc.data() as Map<String, dynamic>)['strength'] ?? "" : "");
    
    int numBatches = isEditing ? (doc.data() as Map<String, dynamic>)['numBatches'] ?? 1 : 1;
    List<String> batchNames = isEditing 
        ? List<String>.from((doc.data() as Map<String, dynamic>)['batchNames'] ?? ["Batch 1"])
        : ["Batch 1"];

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(isEditing ? "Edit Class" : "Add New Class"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedYear,
                  decoration: const InputDecoration(labelText: "Year", prefixIcon: Icon(Icons.calendar_today)),
                  items: ["FE", "SE", "TE", "BE"].map((year) => DropdownMenuItem(value: year, child: Text(year))).toList(),
                  onChanged: (value) => selectedYear = value!,
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: divisionController,
                  decoration: const InputDecoration(labelText: "Division", prefixIcon: Icon(Icons.grid_view), hintText: "e.g. A, B or C"),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: strengthController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: "Strength", prefixIcon: Icon(Icons.people_outline)),
                ),
                const SizedBox(height: 20),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text("Practical Batches", style: TextStyle(fontWeight: FontWeight.bold)),
                    DropdownButton<int>(
                      value: numBatches,
                      items: [1, 2, 3, 4, 5, 6].map((i) => DropdownMenuItem(value: i, child: Text("$i"))).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() {
                            numBatches = val;
                            // Adjust batch names list size
                            if (batchNames.length < numBatches) {
                              for (int i = batchNames.length; i < numBatches; i++) {
                                batchNames.add("Batch ${i + 1}");
                              }
                            } else if (batchNames.length > numBatches) {
                              batchNames = batchNames.sublist(0, numBatches);
                            }
                          });
                        }
                      },
                    ),
                  ],
                ),
                ...List.generate(numBatches, (index) => Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: TextField(
                    decoration: InputDecoration(
                      labelText: "Batch ${index + 1} Name",
                      prefixIcon: const Icon(Icons.label_outline, size: 20),
                      isDense: true,
                    ),
                    controller: TextEditingController(text: batchNames[index])..selection = TextSelection.fromPosition(TextPosition(offset: batchNames[index].length)),
                    onChanged: (val) => batchNames[index] = val,
                  ),
                )),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
            ElevatedButton(
              onPressed: () async {
                if (divisionController.text.isNotEmpty && strengthController.text.isNotEmpty) {
                  final classData = {
                    "year": selectedYear,
                    "division": divisionController.text.trim().toUpperCase(),
                    "strength": strengthController.text.trim(),
                    "numBatches": numBatches,
                    "batchNames": batchNames,
                  };

                  if (isEditing) {
                    await _firestore.collection('classes').doc(doc.id).update(classData);
                  } else {
                    await _firestore.collection('classes').add(classData);
                  }
                  if (mounted) Navigator.pop(context);
                }
              },
              child: const Text("SAVE"),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(String id) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Delete Class"),
        content: const Text("Are you sure you want to delete this class?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
          TextButton(
            onPressed: () async {
              await _firestore.collection('classes').doc(id).delete();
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
      appBar: AppBar(title: const Text("Manage Classes"), centerTitle: true),
      body: StreamBuilder<QuerySnapshot>(
        stream: _firestore.collection('classes').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text("Error loading classes"));
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

          final docs = snapshot.data!.docs;
          if (docs.isEmpty) return const Center(child: Text("No classes added yet. Click + to add."));

          return ListView.builder(
            padding: const EdgeInsets.all(15),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data() as Map<String, dynamic>;
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: primaryColor.withOpacity(0.1),
                    child: Text(data['year'] ?? "??", style: TextStyle(color: primaryColor, fontWeight: FontWeight.bold)),
                  ),
                  title: Text("Division ${data['division']}", style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text("Strength: ${data['strength']} Students | ${data['numBatches'] ?? 1} Batches"),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _showClassDialog(doc)),
                      IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: () => _confirmDelete(doc.id)),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showClassDialog(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
