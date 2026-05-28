import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'timetable_engine.dart';

class GenerateTimetablePage extends StatefulWidget {
  const GenerateTimetablePage({super.key});

  @override
  State<GenerateTimetablePage> createState() => _GenerateTimetablePageState();
}

class _GenerateTimetablePageState extends State<GenerateTimetablePage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _isGenerating = false;
  String _statusText = "Initializing...";

  // Configuration Parameters
  final TextEditingController _lectureDurationController = TextEditingController(text: "60");
  final TextEditingController _practicalDurationController = TextEditingController(text: "120");
  int _practicalBatches = 4; // Default to 4 batches as per user request
  TimeOfDay _startTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 17, minute: 0);

  final Map<String, bool> _workingDays = {
    'Mon': true, 'Tue': true, 'Wed': true, 'Thu': true, 'Fri': true, 'Sat': true,
  };

  String _generationStrategy = "Fresh Generate";
  final Map<String, bool> _selectedClasses = {};

  final List<Map<String, dynamic>> _breaks = [
    {'name': 'Short Break', 'start': const TimeOfDay(hour: 11, minute: 0), 'end': const TimeOfDay(hour: 11, minute: 15)},
    {'name': 'Lunch Break', 'start': const TimeOfDay(hour: 13, minute: 15), 'end': const TimeOfDay(hour: 14, minute: 0)},
  ];

  void _runGenerationAlgorithm() async {
    if (!_selectedClasses.values.contains(true)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please select at least one class"), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() {
      _isGenerating = true;
      _statusText = "Fetching Database Records...";
    });

    try {
      // 1. Fetch all required data from Firestore
      final facultySnap = await _firestore.collection('users').where('role', isEqualTo: 'Faculty').get();
      final roomsSnap = await _firestore.collection('rooms').get();
      final subjectsSnap = await _firestore.collection('subjects').get();

      setState(() => _statusText = "Analyzing Constraints...");
      
      // 2. Prepare data for the engine
      final facultyList = facultySnap.docs.map((d) => d.data()).toList();
      final roomsList = roomsSnap.docs.map((d) => d.data()).toList();
      final subjectsList = subjectsSnap.docs.map((d) => d.data()).toList();
      final targetClassesList = _selectedClasses.entries
          .where((e) => e.value)
          .map((e) => e.key)
          .toList();

      final config = {
        'workingDays': _workingDays.entries.where((e) => e.value).map((e) => e.key).toList(),
        'startTime': "${_startTime.hour.toString().padLeft(2, '0')}:${_startTime.minute.toString().padLeft(2, '0')}",
        'endTime': "${_endTime.hour.toString().padLeft(2, '0')}:${_endTime.minute.toString().padLeft(2, '0')}",
        'lectureDuration': int.parse(_lectureDurationController.text),
        'practicalDuration': int.parse(_practicalDurationController.text),
        'practicalBatches': _practicalBatches,
        'breaks': _breaks.map((b) => {
          'name': b['name'],
          'start': "${b['start'].hour.toString().padLeft(2, '0')}:${b['start'].minute.toString().padLeft(2, '0')}",
          'end': "${b['end'].hour.toString().padLeft(2, '0')}:${b['end'].minute.toString().padLeft(2, '0')}",
        }).toList(),
      };

      setState(() => _statusText = "AI Engine: Optimizing Gaps & Resource Flow...");
      
      // 3. Run the AI-Enhanced Engine
      final engine = TimetableEngine(
        faculty: facultyList,
        rooms: roomsList,
        subjects: subjectsList,
        targetClasses: targetClassesList,
        config: config,
      );

      final result = await engine.generateAI();
      
      // NEW: We no longer block the user with a "Failed" dialog.
      // We always save the result and show it as "Successful with Warnings" if needed.
      final reports = result['reports'] as Map<String, List<String>>;

      setState(() => _statusText = "Uploading to Cloud...");
      
      final generationData = {
        ...result,
        'generatedAt': FieldValue.serverTimestamp(),
        'config': config,
      };

      await _firestore.collection('timetables').doc('current').set(generationData);
      
      await _firestore.collection('timetable_history').add({
        ...generationData,
        'timestamp': FieldValue.serverTimestamp(),
        'targetClasses': targetClassesList,
        'config': config,
        'status': 'Success'
      });

      if (mounted) {
        setState(() => _isGenerating = false);
        _showSuccessDialog(reports);
      }
    } catch (e) {
      debugPrint("Generation Error: $e");
      
      await _firestore.collection('timetable_history').add({
        'timestamp': FieldValue.serverTimestamp(),
        'error': e.toString(),
        'status': 'Failed'
      });

      if (mounted) {
        setState(() => _isGenerating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red)
        );
      }
    }
  }

  void _showSuccessDialog(Map<String, List<String>> reports) {
    bool hasWarnings = reports.values.any((logs) => logs.isNotEmpty);
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(hasWarnings ? Icons.warning_amber_rounded : Icons.check_circle, 
                 color: hasWarnings ? Colors.orange : Colors.green), 
            const SizedBox(width: 10), 
            Text(hasWarnings ? "Generated with Warnings" : "Building Successful")
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(hasWarnings 
              ? "The timetable was generated, but some subjects couldn't fit into the standard slots. You can manually adjust them in the viewer."
              : "The Timetable has been successfully generated following all scheduling rules."),
            if (hasWarnings) ...[
              const SizedBox(height: 15),
              const Text("Issues to review:", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              Container(
                constraints: const BoxConstraints(maxHeight: 100),
                margin: const EdgeInsets.only(top: 5),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.orange[50], borderRadius: BorderRadius.circular(8)),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: reports.entries.expand((e) => e.value.map((l) => Text("• ${e.key}: $l", style: const TextStyle(fontSize: 11)))).toList(),
                  ),
                ),
              )
            ]
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              // Navigate to viewer (assuming there's a way, or just stay here)
            }, 
            child: const Text("VIEW TIMETABLE")
          ),
        ],
      ),
    );
  }

  void _showFailureDialog(Map<String, List<String>> reports) {
    // Generate intelligent solutions based on the report content
    List<String> solutions = [];
    bool hasPracticalIssue = false;
    bool hasLectureIssue = false;

    for (var logs in reports.values) {
      for (var log in logs) {
        if (log.contains("Batch")) hasPracticalIssue = true;
        if (log.contains("lectures")) hasLectureIssue = true;
      }
    }

    if (hasPracticalIssue) {
      solutions.add("Add more Labs in the 'Rooms' management section.");
      solutions.add("Reduce 'Number of Groups' in Step 2 to lower resource demand.");
      solutions.add("Assign more Faculty members to these practical subjects.");
    }
    if (hasLectureIssue) {
      solutions.add("Extend the 'End Time' in Step 4 to create more available slots.");
      solutions.add("Check if Faculty members have these subjects in their 'Teachable' list.");
      solutions.add("Reduce the number of 'Weekly Lectures' for high-frequency subjects.");
    }
    if (solutions.isEmpty) {
      solutions.add("Check for overlapping 'Break' times that might block all slots.");
      solutions.add("Try using the 'Optimize Existing' strategy.");
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.report_problem_rounded, color: Colors.red), 
            const SizedBox(width: 10), 
            Text("Building Failed")
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Constraints could not be 100% satisfied.",
                style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
              ),
              const SizedBox(height: 15),
              const Text("Unresolved Issues:", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 5),
              Container(
                constraints: const BoxConstraints(maxHeight: 150),
                decoration: BoxDecoration(
                  color: Colors.red[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red[200]!),
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(8),
                  children: reports.entries.expand((e) {
                    if (e.value.isEmpty) return <Widget>[];
                    return [
                      Text(e.key, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ...e.value.map((log) => Text("• $log", style: const TextStyle(fontSize: 11, color: Colors.red))),
                    ];
                  }).toList(),
                ),
              ),
              const SizedBox(height: 20),
              Text("Recommended Solutions:", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.green[800])),
              const SizedBox(height: 8),
              ...solutions.map((s) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.lightbulb_outline, size: 14, color: Colors.green),
                    const SizedBox(width: 8),
                    Expanded(child: Text(s, style: const TextStyle(fontSize: 12, color: Colors.black87))),
                  ],
                ),
              )),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context), 
            child: const Text("ADJUST INPUTS & RETRY", style: TextStyle(fontWeight: FontWeight.bold))
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(title: const Text("Generate Timetable", style: TextStyle(fontWeight: FontWeight.bold)), centerTitle: true),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSectionHeader("Step 1: Working Days"),
                Wrap(spacing: 8, children: _workingDays.keys.map((day) => FilterChip(label: Text(day), selected: _workingDays[day]!, onSelected: (val) => setState(() => _workingDays[day] = val))).toList()),
                const SizedBox(height: 25),
                
                _buildSectionHeader("Step 2: Practical Batches (Groups)"),
                Row(
                  children: [
                    const Text("Number of Groups: ", style: TextStyle(fontSize: 14)),
                    DropdownButton<int>(
                      value: _practicalBatches,
                      items: [1, 2, 3, 4].map((i) => DropdownMenuItem(value: i, child: Text(i.toString()))).toList(),
                      onChanged: (val) => setState(() => _practicalBatches = val!),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(child: Text("(Class will be divided into this many batches for practicals)", style: TextStyle(fontSize: 11, color: Colors.grey))),
                  ],
                ),
                const SizedBox(height: 25),

                _buildSectionHeader("Step 3: Durations (min)"),
                Row(children: [Expanded(child: _buildDurationField("Lecture", _lectureDurationController)), const SizedBox(width: 15), Expanded(child: _buildDurationField("Practical", _practicalDurationController))]),
                const SizedBox(height: 25),
                _buildSectionHeader("Step 4: Daily Window"),
                Row(children: [Expanded(child: _buildTimePicker("Start Time", _startTime, (time) => setState(() => _startTime = time))), const SizedBox(width: 15), Expanded(child: _buildTimePicker("End Time", _endTime, (time) => setState(() => _endTime = time)))]),
                const SizedBox(height: 25),
                _buildSectionHeader("Step 5: Break Setup"),
                ..._breaks.asMap().entries.map((entry) => Card(child: ListTile(leading: const Icon(Icons.restaurant, color: Colors.orange), title: Text(entry.value['name']), subtitle: Text("${entry.value['start'].format(context)} - ${entry.value['end'].format(context)}"), trailing: IconButton(icon: const Icon(Icons.access_time), onPressed: () => _editBreak(entry.key))))),
                const SizedBox(height: 25),
                _buildSectionHeader("Step 6: Strategy"),
                DropdownButtonFormField<String>(value: _generationStrategy, items: ["Fresh Generate", "Optimize Existing"].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(), onChanged: (val) => setState(() => _generationStrategy = val!), decoration: const InputDecoration(border: OutlineInputBorder())),
                const SizedBox(height: 40),
                _buildSectionHeader("Step 7: Select Batches"),
                StreamBuilder<QuerySnapshot>(
                  stream: _firestore.collection('classes').snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: LinearProgressIndicator());
                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return const Text("No classes found.");

                    final classDocs = snapshot.data!.docs;
                    return Wrap(
                      spacing: 8,
                      children: classDocs.map((doc) {
                        final data = doc.data() as Map<String, dynamic>;
                        final className = "${data['year']} - Div ${data['division']}";
                        if (!_selectedClasses.containsKey(className)) _selectedClasses[className] = false;
                        return FilterChip(label: Text(className), selected: _selectedClasses[className] ?? false, onSelected: (val) => setState(() => _selectedClasses[className] = val));
                      }).toList(),
                    );
                  },
                ),
                const SizedBox(height: 40),
                SizedBox(width: double.infinity, height: 55, child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: primaryColor, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))), onPressed: _isGenerating ? null : _runGenerationAlgorithm, icon: const Icon(Icons.bolt), label: const Text("RUN GENERATOR"))),
              ],
            ),
          ),
          if (_isGenerating) Container(color: Colors.black54, child: Center(child: Card(child: Padding(padding: const EdgeInsets.all(30), child: Column(mainAxisSize: MainAxisSize.min, children: [const CircularProgressIndicator(), const SizedBox(height: 20), Text(_statusText, style: const TextStyle(fontWeight: FontWeight.bold))]))))),
        ],
      ),
    );
  }

  void _editBreak(int index) async {
    final nameController = TextEditingController(text: _breaks[index]['name']);
    TimeOfDay selectedStart = _breaks[index]['start'];
    TimeOfDay selectedEnd = _breaks[index]['end'];

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text("Edit Break"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: "Break Name",
                  prefixIcon: Icon(Icons.restaurant),
                ),
              ),
              const SizedBox(height: 15),
              ListTile(
                title: const Text("Start Time"),
                trailing: Text(selectedStart.format(context)),
                onTap: () async {
                  final time = await showTimePicker(context: context, initialTime: selectedStart);
                  if (time != null) setDialogState(() => selectedStart = time);
                },
              ),
              ListTile(
                title: const Text("End Time"),
                trailing: Text(selectedEnd.format(context)),
                onTap: () async {
                  final time = await showTimePicker(context: context, initialTime: selectedEnd);
                  if (time != null) setDialogState(() => selectedEnd = time);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _breaks[index] = {
                    'name': nameController.text.trim(),
                    'start': selectedStart,
                    'end': selectedEnd,
                  };
                });
                Navigator.pop(context);
              },
              child: const Text("SAVE"),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)));
  Widget _buildDurationField(String label, TextEditingController ctrl) => TextField(controller: ctrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()));
  Widget _buildTimePicker(String label, TimeOfDay time, Function(TimeOfDay) onSelected) => InkWell(onTap: () async { final p = await showTimePicker(context: context, initialTime: time); if (p != null) onSelected(p); }, child: Container(padding: const EdgeInsets.all(15), decoration: BoxDecoration(border: Border.all(color: Colors.grey[300]!), borderRadius: BorderRadius.circular(15)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: const TextStyle(fontSize: 11)), Text(time.format(context), style: const TextStyle(fontWeight: FontWeight.bold))])));
}
