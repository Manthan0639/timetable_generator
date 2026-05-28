import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class MySubjectsPage extends StatefulWidget {
  const MySubjectsPage({super.key});

  @override
  State<MySubjectsPage> createState() => _MySubjectsPageState();
}

class _MySubjectsPageState extends State<MySubjectsPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final User? _user = FirebaseAuth.instance.currentUser;
  List<String> _mySubjectNames = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchMySubjects();
  }

  Future<void> _fetchMySubjects() async {
    if (_user == null) return;
    try {
      DocumentSnapshot userDoc = await _firestore.collection('users').doc(_user!.uid).get();
      if (userDoc.exists) {
        setState(() {
          _mySubjectNames = List<String>.from(userDoc.get('teachableSubjects') ?? []);
        });
      }
    } catch (e) {
      debugPrint("Error fetching subjects: $e");
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _showAddInfoDialog(String subjectName) async {
    // Check if info already exists
    DocumentSnapshot infoDoc = await _firestore.collection('subject_info').doc(subjectName).get();
    Map<String, dynamic>? data = infoDoc.data() as Map<String, dynamic>?;

    final syllabusController = TextEditingController(text: data?['syllabus'] ?? "");
    final booksController = TextEditingController(text: data?['books'] ?? "");
    final notesController = TextEditingController(text: data?['notes'] ?? "");

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Manage Info: $subjectName"),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: syllabusController, decoration: const InputDecoration(labelText: "Syllabus Link / Details")),
              TextField(controller: booksController, decoration: const InputDecoration(labelText: "Reference Books")),
              TextField(controller: notesController, decoration: const InputDecoration(labelText: "Notes / Resources"), maxLines: 3),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
          ElevatedButton(
            onPressed: () async {
              await _firestore.collection('subject_info').doc(subjectName).set({
                'syllabus': syllabusController.text.trim(),
                'books': booksController.text.trim(),
                'notes': notesController.text.trim(),
                'lastUpdatedBy': _user!.uid,
                'timestamp': FieldValue.serverTimestamp(),
              }, SetOptions(merge: true));
              if (mounted) Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Info Updated")));
            },
            child: const Text("SAVE"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text("My Expertise Subjects"), centerTitle: true),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _mySubjectNames.isEmpty
              ? const Center(child: Text("No subjects assigned. Update your profile."))
              : ListView.builder(
                  padding: const EdgeInsets.all(15),
                  itemCount: _mySubjectNames.length,
                  itemBuilder: (context, index) {
                    final sub = _mySubjectNames[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                      child: ListTile(
                        leading: CircleAvatar(backgroundColor: primaryColor.withOpacity(0.1), child: const Icon(Icons.book)),
                        title: Text(sub, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: const Text("Manage resources and details"),
                        trailing: IconButton(
                          icon: Icon(Icons.edit_note, color: primaryColor),
                          onPressed: () => _showAddInfoDialog(sub),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
