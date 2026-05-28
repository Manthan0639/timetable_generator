import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class TimetableHistoryPage extends StatelessWidget {
  const TimetableHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final FirebaseFirestore firestore = FirebaseFirestore.instance;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Generation History", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: firestore.collection('timetable_history').orderBy('timestamp', descending: true).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.history_toggle_off, size: 80, color: Colors.grey[300]),
                  const SizedBox(height: 10),
                  const Text("No generation history yet.", style: TextStyle(color: Colors.grey)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: snapshot.data!.docs.length,
            itemBuilder: (context, index) {
              final data = snapshot.data!.docs[index].data() as Map<String, dynamic>;
              final timestamp = (data['timestamp'] as Timestamp?)?.toDate();
              final status = data['status'] ?? 'Unknown';
              final targetClasses = (data['targetClasses'] as List<dynamic>?)?.length ?? 0;

              return InkWell(
                onTap: status == 'Success' 
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => HistoricalTimetableListView(
                          data: data,
                          title: "Generated on ${timestamp != null ? DateFormat('MMM dd, yyyy').format(timestamp) : 'Recently'}",
                        ),
                      ),
                    )
                  : null,
                borderRadius: BorderRadius.circular(30),
                child: _buildHistoryCard(
                  context,
                  status == 'Success' ? "Generated for $targetClasses Batches" : "Generation Failed",
                  Icons.history,
                  const Color(0xFF4527A0),
                  subtitle: timestamp != null ? DateFormat('MMM dd, yyyy • hh:mm a').format(timestamp) : "Recently",
                  status: status,
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildHistoryCard(BuildContext context, String title, IconData icon, Color color, {required String subtitle, required String status}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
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
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: status == 'Success' ? Colors.green.withOpacity(0.1) : Colors.red.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                status == 'Success' ? Icons.check_circle_outline : Icons.error_outline,
                color: status == 'Success' ? Colors.green : Colors.red,
                size: 24,
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title, 
                    style: const TextStyle(
                      fontSize: 16, 
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1A1A1A),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            if (status == 'Success')
              const Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }
}

class HistoricalTimetableListView extends StatelessWidget {
  final Map<String, dynamic> data;
  final String title;
  const HistoricalTimetableListView({super.key, required this.data, required this.title});

  @override
  Widget build(BuildContext context) {
    final schedule = data['schedule'] as Map<String, dynamic>;
    final classes = schedule.keys.toList();
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)), centerTitle: true),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Select Class to View", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2, 
                  crossAxisSpacing: 15, 
                  mainAxisSpacing: 15, 
                  childAspectRatio: 1.2,
                ),
                itemCount: classes.length,
                itemBuilder: (context, index) {
                  final className = classes[index];
                  
                  return Card(
                    elevation: 4,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    child: InkWell(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => HistoricalTimetableDetailsPage(
                              className: className,
                              data: data,
                            ),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Colors.white, primaryColor.withOpacity(0.05)],
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.grid_on_rounded, color: primaryColor, size: 35),
                            const SizedBox(height: 12),
                            Text(
                              className, 
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: primaryColor),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HistoricalTimetableDetailsPage extends StatefulWidget {
  final String className;
  final Map<String, dynamic> data;
  const HistoricalTimetableDetailsPage({super.key, required this.className, required this.data});

  @override
  State<HistoricalTimetableDetailsPage> createState() => _HistoricalTimetableDetailsPageState();
}

class _HistoricalTimetableDetailsPageState extends State<HistoricalTimetableDetailsPage> {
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

  final List<String> weekDaysSequence = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  Future<void> _generatePdf(Map<String, dynamic> schedule, List<dynamic> timeSlots, List<String> availableDays) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        build: (pw.Context context) {
          return pw.Column(
            children: [
              pw.Header(
                level: 0,
                child: pw.Text("Timetable: ${widget.className}", style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
              ),
              pw.SizedBox(height: 20),
              pw.Table(
                border: pw.TableBorder.all(),
                children: [
                  pw.TableRow(
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(5),
                        child: pw.Text("TIME", style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                      ),
                      ...availableDays.map((day) => pw.Padding(
                        padding: const pw.EdgeInsets.all(5),
                        child: pw.Text(day.toUpperCase(), style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                      )).toList(),
                    ],
                  ),
                  ...List.generate(timeSlots.length, (slotIdx) {
                    final slotInfo = timeSlots[slotIdx] as Map<String, dynamic>;
                    final bool isBreak = slotInfo['type'] == 'break';

                    return pw.TableRow(
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(5),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text("${slotInfo['start']} - ${slotInfo['end']}", style: pw.TextStyle(fontSize: 8)),
                              if (isBreak) pw.Text(slotInfo['name'] ?? "BREAK", style: pw.TextStyle(fontSize: 8, color: PdfColors.orange)),
                            ],
                          ),
                        ),
                        ...availableDays.map((day) {
                          final List<dynamic> daySlots = schedule[day];
                          final cell = daySlots[slotIdx];

                          if (isBreak) return pw.Padding(padding: const pw.EdgeInsets.all(5), child: pw.Text("---"));
                          if (cell == null) return pw.Padding(padding: const pw.EdgeInsets.all(5), child: pw.Text("FREE", style: const pw.TextStyle(color: PdfColors.grey)));

                          if (cell['type'] == 'Practical') {
                            final List<dynamic> batches = cell['batches'] ?? [];

                            if (batches.isNotEmpty) {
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
                          }

                          return pw.Padding(
                            padding: const pw.EdgeInsets.all(5),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(cell['sub'] ?? "", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
                                pw.Text("Prof. ${cell['fac'] ?? ""}", style: const pw.TextStyle(fontSize: 8)),
                                pw.Text("Room: ${cell['room'] ?? ""}", style: const pw.TextStyle(fontSize: 8)),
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

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final schedule = widget.data['schedule'] as Map<String, dynamic>;
    final timeSlots = widget.data['timeSlots'] as List<dynamic>;
    final classSchedule = schedule[widget.className] as Map<String, dynamic>;
    final availableDays = weekDaysSequence.where((day) => classSchedule.containsKey(day)).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text("${widget.className} - Historical", style: const TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.download),
            onPressed: () => _generatePdf(classSchedule, timeSlots, availableDays),
            tooltip: "Download PDF",
          ),
        ],
      ),
      body: InteractiveViewer(
        constrained: false,
        boundaryMargin: const EdgeInsets.all(20),
        minScale: 0.1,
        maxScale: 2.0,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Table(
            defaultColumnWidth: const FixedColumnWidth(150),
            border: TableBorder.all(color: Colors.grey[400]!, width: 1.5),
            children: [
              TableRow(
                decoration: BoxDecoration(color: primaryColor.withOpacity(0.15)),
                children: [
                  const Padding(
                    padding: EdgeInsets.all(15), 
                    child: Text("TIME", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16), textAlign: TextAlign.center)
                  ),
                  ...availableDays.map((day) => Padding(
                    padding: const EdgeInsets.all(15), 
                    child: Text(day.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16), textAlign: TextAlign.center)
                  )).toList(),
                ],
              ),
              ...List.generate(timeSlots.length, (slotIdx) {
                final slotInfo = timeSlots[slotIdx] as Map<String, dynamic>;
                final bool isBreak = slotInfo['type'] == 'break';

                return TableRow(
                  children: [
                    Container(
                      height: 110,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: Colors.grey[100]),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(slotInfo['start'] ?? "", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          const Text("to", style: TextStyle(fontSize: 10, color: Colors.grey)),
                          Text(slotInfo['end'] ?? "", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          if (isBreak) 
                            Text(slotInfo['name']?.toUpperCase() ?? "BREAK", style: const TextStyle(fontSize: 11, color: Colors.deepOrange, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    ...availableDays.map((day) {
                      final List<dynamic> daySlots = classSchedule[day];
                      final cell = daySlots[slotIdx];

                      if (isBreak) {
                        return Container(height: 110, color: Colors.grey[200], alignment: Alignment.center, child: const Text("---", style: TextStyle(color: Colors.grey)));
                      }

                      if (cell == null) {
                        return Container(height: 110, alignment: Alignment.center, child: Text("FREE", style: TextStyle(color: Colors.grey[300], fontSize: 12)));
                      }

                      final bool isPractical = cell['type'] == 'Practical';
                      final List<dynamic> batches = (cell['batches'] as List<dynamic>? ?? []);
                      final Color cellColor = _parseColor(cell['color'], isPractical ? const Color(0xFFFFF3E0) : const Color(0xFFE8EAF6));
                      final bool isContinuation = cell['isContinuation'] == true;

                      return Container(
                        height: 110,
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
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 2, offset: const Offset(0, 2))],
                        ),
                        padding: const EdgeInsets.all(10),
                        child: (isPractical)
                            ? (batches.isNotEmpty)
                                ? _buildBatchLayout(batches)
                                : _buildLectureLayout(cell)
                            : _buildLectureLayout(cell),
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
        Text(cell['sub'] ?? "", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black87), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
        const Divider(height: 10, thickness: 0.5),
        Text("Prof. ${cell['fac'] ?? ""}", style: const TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w500), textAlign: TextAlign.center),
        const SizedBox(height: 2),
        Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.white.withOpacity(0.5), borderRadius: BorderRadius.circular(5)), child: Text("Room: ${cell['room'] ?? ""}", style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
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
}
