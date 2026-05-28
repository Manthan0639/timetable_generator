import 'dart:io';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

const String driveFolderId = "1wB67fzmFVeFc7a5xVx4ZuryHlPqzkZjs";

class GoogleDriveService {
  static final GoogleSignIn googleSignIn = GoogleSignIn(
    serverClientId: "331213917853-f78eu3608hbb46kpn5drfahp3bvqel8g.apps.googleusercontent.com",
    scopes: [
      'email',
      'https://www.googleapis.com/auth/drive.file',
    ],
  );

  Future<drive.DriveApi?> getDriveApi() async {
    try {
      GoogleSignInAccount? account = await googleSignIn.signInSilently();
      account ??= await googleSignIn.signIn();
      
      if (account == null) return null;

      final authHeaders = await account.authHeaders;
      final authenticateClient = GoogleAuthClient(authHeaders);

      return drive.DriveApi(authenticateClient);
    } catch (e) {
      print("Google Drive Auth Error: $e");
      return null;
    }
  }

  Future<String?> uploadImage(File imageFile, {String? oldFileUrl}) async {
    try {
      final driveApi = await getDriveApi();
      if (driveApi == null) {
        throw Exception("Failed to connect to Google Drive. Please try logging in again.");
      }

      // 1. Delete old photo if it exists
      if (oldFileUrl != null && oldFileUrl.contains("id=")) {
        try {
          String oldFileId = oldFileUrl.split("id=").last;
          await driveApi.files.delete(oldFileId);
        } catch (e) {
          print("Note: Could not delete old file: $e");
        }
      }

      // 2. Prepare upload metadata
      var fileMetadata = drive.File();
      fileMetadata.name = "profile_${DateTime.now().millisecondsSinceEpoch}.jpg";
      fileMetadata.parents = [driveFolderId];

      drive.File uploadedFile;
      try {
        // Create a fresh media stream for the first attempt
        var media = drive.Media(imageFile.openRead(), imageFile.lengthSync());
        uploadedFile = await driveApi.files.create(fileMetadata, uploadMedia: media);
      } catch (e) {
        // If folder is not found (404), fallback to root Drive
        if (e.toString().contains("404")) {
          print("Folder not found, uploading to root Drive instead.");
          fileMetadata.parents = null; 
          
          // IMPORTANT: Create a NEW media stream for the retry
          var fallbackMedia = drive.Media(imageFile.openRead(), imageFile.lengthSync());
          uploadedFile = await driveApi.files.create(fileMetadata, uploadMedia: fallbackMedia);
        } else {
          rethrow;
        }
      }

      String? fileId = uploadedFile.id;

      if (fileId != null) {
        // 3. Set permissions so the link is viewable
        var permission = drive.Permission();
        permission.type = "anyone";
        permission.role = "reader";
        
        await driveApi.permissions.create(permission, fileId);
        return fileId;
      }
      return null;
    } catch (e) {
      print("Error in uploadImage: $e");
      rethrow;
    }
  }
}

class GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _client.send(request);
  }
}
