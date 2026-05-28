import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../admin/admin_home_page.dart';
import '../homescreen/faculty_home_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _isLoading = false;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Updated with the Client ID from your google-services.json
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    serverClientId: "331213917853-f78eu3608hbb46kpn5drfahp3bvqel8g.apps.googleusercontent.com",
    scopes: [
      'email',
      'https://www.googleapis.com/auth/drive.file',
    ],
  );

  final String adminEmail = "wasave.manthan22@rmcet.com";

  Future<void> _handleGoogleSignIn() async {
    setState(() => _isLoading = true);
    try {
      await _googleSignIn.signOut();
      
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        setState(() => _isLoading = false);
        return;
      }

      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      UserCredential userCredential = await _auth.signInWithCredential(credential);
      User? user = userCredential.user;

      if (user != null) {
        bool isAdmin = user.email == adminEmail;
        
        final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        
        String assignedRole = isAdmin ? 'Admin' : 'Faculty';
        
        if (!userDoc.exists) {
          await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
            'fullName': user.displayName ?? (isAdmin ? "System Admin" : "Faculty Member"),
            'email': user.email,
            'role': assignedRole,
            'photoUrl': user.photoURL,
            'createdAt': FieldValue.serverTimestamp(),
          });
        } else {
          // Update photo URL if it changed or wasn't set
          Map<String, dynamic> updates = {};
          if (user.photoURL != null && userDoc.data()?['photoUrl'] == null) {
            updates['photoUrl'] = user.photoURL;
          }
          if (isAdmin && userDoc.get('role') != 'Admin') {
            updates['role'] = 'Admin';
          }
          if (updates.isNotEmpty) {
            await FirebaseFirestore.instance.collection('users').doc(user.uid).update(updates);
          }
        }

        if (mounted) {
          if (assignedRole == 'Admin' || (userDoc.exists && userDoc.get('role') == 'Admin')) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const AdminHomePage()),
            );
          } else {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const FacultyHomePage()),
            );
          }
        }
      }
    } catch (e) {
      debugPrint("Google Sign-In Error: $e");
      if (mounted) {
        String errorMessage = "Google Sign-In Failed";
        if (e.toString().contains("12500") || e.toString().contains("ApiException: 10")) {
          errorMessage = "Sign-In Configuration Error: Please ensure SHA-1 and Support Email are set in the Firebase Console.";
        } else if (e is FirebaseAuthException) {
          errorMessage = e.message!;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMessage), backgroundColor: Colors.red, duration: const Duration(seconds: 5)),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Hero(
                  tag: 'logo',
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: primaryColor.withOpacity(0.05),
                      shape: BoxShape.circle,
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/logo.png',
                        height: 200,
                        width: 200,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 30),
                Text(
                  "Time Table Generator",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold, 
                    color: Colors.deepPurple[800],
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  "Smart Scheduling for Institutions",
                  style: TextStyle(fontSize: 14, color: Colors.grey),
                ),
                const SizedBox(height: 80),
                
                if (_isLoading)
                  const CircularProgressIndicator()
                else
                  Column(
                    children: [
                      const Text(
                        "Welcome! Please sign in to continue",
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 30),
                      SizedBox(
                        width: double.infinity,
                        height: 60,
                        child: ElevatedButton.icon(
                          onPressed: _handleGoogleSignIn,
                          icon: Image.asset(
                            'assets/google-logo.png',
                            height: 24,
                            errorBuilder: (context, error, stackTrace) => Icon(
                              Icons.login,
                              color: primaryColor,
                              size: 24,
                            ),
                          ),
                          label: const Text(
                            "Continue with Google",
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16, 
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black87,
                            elevation: 2,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                              side: BorderSide(color: Colors.grey.shade300),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 100),
                const Text(
                  "By continuing, you agree to our Terms & Privacy Policy",
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
