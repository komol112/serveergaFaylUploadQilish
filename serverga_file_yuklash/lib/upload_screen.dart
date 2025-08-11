import 'dart:developer';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import 'upload_api.dart';
import 'permission_service.dart';

class UploadScreen extends StatefulWidget {
  const UploadScreen({super.key});

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> {
  List<String> files = [];
  List<Map<String, dynamic>> filesInfo = [];
  bool loading = false;
  Map<String, int> downloadProgress = {};

  @override
  void initState() {
    super.initState();
    _loadFiles();
  }

  Future<void> _loadFiles() async {
    setState(() => loading = true);
    try {
      final response = await UploadApi.listFiles();
      final data = response.data;

      if (data is Map && data['files'] is List) {
        filesInfo = List<Map<String, dynamic>>.from(data['files']);
        files = filesInfo
            .map<String>((file) => file['filename'].toString())
            .toList();
      } else {
        files = [];
        filesInfo = [];
      }
    } catch (e) {
      log("Fayllarni olishda xatolik: $e");
      files = [];
      filesInfo = [];
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Fayllarni yuklashda xatolik yuz berdi"),
          ),
        );
      }
    }
    setState(() => loading = false);
  }

  Future<void> _uploadSingle() async {
    if (!await PermissionService.requestPhotosPermission()) return;

    final result = await FilePicker.platform.pickFiles(
      allowMultiple: false,
      type: FileType.image,
    );
    if (result == null) return;

    final file = File(result.files.single.path!);

    try {
      setState(() => loading = true);
      await UploadApi.uploadSingle(file);
      await _loadFiles();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Fayl muvaffaqiyatli yuklandi")),
        );
      }
    } catch (e) {
      log("Yuklashda xato: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Faylni yuklashda xatolik yuz berdi")),
        );
      }
    } finally {
      setState(() => loading = false);
    }
  }

  Future<void> _uploadMultiple() async {
    if (!await PermissionService.requestPhotosPermission()) return;

    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.image,
    );
    if (result == null || result.files.isEmpty) return;

    final selectedFiles = result.paths
        .whereType<String>()
        .map((p) => File(p))
        .toList();

    try {
      setState(() => loading = true);
      await UploadApi.uploadMultiple(selectedFiles);
      await _loadFiles();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Fayllar muvaffaqiyatli yuklandi")),
        );
      }
    } catch (e) {
      log("Yuklashda xato: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Fayllarni yuklashda xatolik yuz berdi"),
          ),
        );
      }
    } finally {
      setState(() => loading = false);
    }
  }

  /// URL to‘g‘ri shaklda hosil qiluvchi funksiya
  String prepareUrl(String? rawUrl, String filename) {
    if (rawUrl != null) {
      var url = rawUrl;
      if (!url.startsWith('http')) {
        // boshidagi '/' ni olib tashlaymiz
        url = url.startsWith('/') ? url.substring(1) : url;
        // Uri resolve yordamida to‘liq URL hosil qilamiz
        return Uri.parse(UploadApi.baseUrl).resolve(url).toString();
      }
      return url;
    }
    // agar rawUrl bo‘lmasa default yo‘lni qaytaradi
    return Uri.parse(UploadApi.baseUrl).resolve('files/$filename').toString();
  }

  Widget _buildFileCard(String filename) {
    Map<String, dynamic>? fileInfo;
    try {
      fileInfo = filesInfo.firstWhere((f) => f['filename'] == filename);
    } catch (_) {
      fileInfo = null;
    }

    final url = prepareUrl(fileInfo?['url'], filename);
    final progress = downloadProgress[filename];

    return Container(
      width: 100,
      height: 100,
      padding: EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.blueGrey),
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: Colors.grey.shade200,
              ),
              child: Image.network(
                width: double.infinity,
                height: 200,
                url,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  debugPrint('Rasm yuklash xatosi: $error');
                  return const Icon(
                    Icons.broken_image,
                    size: 50,
                    color: Colors.red,
                  );
                },
              ),
            ),
          ),
          Text(
            maxLines: 1,

            filename,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 10,
              overflow: TextOverflow.ellipsis,
            ),
          ),

          // Padding(
          //   padding: const EdgeInsets.only(top: 6),
          //   child: LinearProgressIndicator(
          //     value: progress / 100,
          //     minHeight: 6,
          //     backgroundColor: Colors.grey.shade300,
          //     color: Colors.blueAccent,
          //   ),
          // ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                style: IconButton.styleFrom(
                  padding: EdgeInsetsGeometry.zero,
                  fixedSize: Size(0, 0),
                ),
                icon: const Icon(
                  Icons.download_rounded,
                  color: Colors.green,
                  size: 30,
                ),
                tooltip: "Yuklab olish",
                onPressed: progress == null
                    ? () => _downloadFile(filename)
                    : null,
              ),

              IconButton(
                style: IconButton.styleFrom(
                  padding: EdgeInsets.all(0),
                  fixedSize: Size(0, 0),
                ),
                icon: const Icon(
                  Icons.delete_forever,
                  color: Colors.redAccent,
                  size: 30,
                ),
                tooltip: "O‘chirish",
                onPressed: () => _confirmDelete(filename),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _downloadFile(String filename) async {
    if (!await PermissionService.requestPhotosPermission()) return;

    Map<String, dynamic>? fileInfo;
    try {
      fileInfo = filesInfo.firstWhere((f) => f['filename'] == filename);
    } catch (_) {
      fileInfo = null;
    }

    final url = prepareUrl(fileInfo?['url'], filename);

    final downloadPath = await _getDownloadPath();
    final savePath = p.join(downloadPath, filename);

    downloadProgress[filename] = 0;
    setState(() {});

    try {
      await UploadApi.downloadFile(url, savePath, (received, total) {
        if (total != -1) {
          int progress = ((received / total) * 100).floor();
          setState(() {
            downloadProgress[filename] = progress;
          });
        }
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "$filename muvaffaqiyatli yuklab olindi.\nSaqlangan joy: $savePath",
            ),
          ),
        );
      }
    } catch (e) {
      log("Yuklab olishda xato: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Faylni yuklab olishda xatolik yuz berdi"),
          ),
        );
      }
    } finally {
      downloadProgress.remove(filename);
      setState(() {});
    }
  }

  Future<String> _getDownloadPath() async {
    if (Platform.isAndroid) {
      final downloadDir = Directory('/storage/emulated/0/Download');
      if (await downloadDir.exists()) {
        return downloadDir.path;
      }
      return Directory.current.path;
    } else if (Platform.isIOS) {
      return Directory.current.path;
    }
    return Directory.current.path;
  }

  void _confirmDelete(String fileName) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Faylni o‘chirishni tasdiqlang"),
        content: Text("$fileName faylini o‘chirilsinmi?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Bekor qilish"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _deleteFile(fileName);
            },
            child: const Text("O‘chirish"),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteFile(String filename) async {
    try {
      setState(() => loading = true);
      await UploadApi.deleteFile(filename);
      await _loadFiles();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("$filename fayli o‘chirildi")));
      }
    } catch (e) {
      log("O‘chirishda xato: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Faylni o‘chirishda xatolik yuz berdi")),
        );
      }
    } finally {
      setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text(
          "📂 File Upload Example",
          style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,

        // iconTheme: const IconThemeData(color: Colors.black87),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : files.isEmpty
          ? const Center(
              child: Text(
                "Hozircha fayl yo‘q",
                style: TextStyle(fontSize: 18, color: Colors.black54),
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadFiles,
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: GridView.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.63,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),

                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(top: 12, bottom: 80),
                  itemCount: files.length,
                  itemBuilder: (context, index) => _buildFileCard(files[index]),
                ),
              ),
            ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
          color: Colors.white,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: loading ? null : _uploadSingle,
                  icon: const Icon(Icons.file_upload),
                  label: const Text("Upload Single"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: loading ? null : _uploadMultiple,
                  icon: const Icon(Icons.upload_file),
                  label: const Text("Upload Multiple"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(255, 0, 112, 204),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
