import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:collection/collection.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

// --- Main Application Widget ---

void main() {
  runApp(const HuffmanApp());
}

class HuffmanApp extends StatelessWidget {
  const HuffmanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Huffman Compressor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.teal,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF121212),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1F1F1F),
          elevation: 0,
        ),
        cardTheme: CardTheme(
          color: const Color(0xFF1E1E1E),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: Colors.grey[800]!),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.teal,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
        textTheme: const TextTheme(
          bodyLarge: TextStyle(color: Colors.white70),
          bodyMedium: TextStyle(color: Colors.white70),
          headlineSmall: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          titleMedium: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

// --- Home Screen UI ---

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _status = 'Select an operation';
  String _originalSize = '';
  String _compressedSize = '';
  String _compressionRatio = '';
  Map<String, String> _huffmanCodes = {};
  bool _isLoading = false;

  void _resetStats() {
    setState(() {
      _originalSize = '';
      _compressedSize = '';
      _compressionRatio = '';
      _huffmanCodes = {};
    });
  }

  Future<void> _compressFile() async {
    _resetStats();
    try {
      final result = await FilePicker.platform.pickFiles();
      if (result == null) return;

      final file = File(result.files.single.path!);
      final text = await file.readAsString();
      final fileName = result.files.single.name.split('.').first;

      if(text.isEmpty) {
        _showSnackBar('Error: The selected file is empty.', isError: true);
        return;
      }

      setState(() {
        _isLoading = true;
        _status = 'Compressing file...';
      });

      // Perform Huffman encoding
      final codec = HuffmanCodec();
      final compressedData = codec.encode(text);
      final huffmanCodes = codec.huffmanCodes;

      // Prepare file for saving
      final header = jsonEncode(huffmanCodes);
      final headerBytes = utf8.encode(header);

      // File format: [4-byte header length][header JSON][1-byte padding bits][compressed data]
      final builder = BytesBuilder();
      builder.add(Uint8List(4)..buffer.asByteData().setInt32(0, headerBytes.length));
      builder.add(headerBytes);
      builder.addByte(compressedData.paddingBits);
      builder.add(compressedData.data);

      final finalBytes = builder.toBytes();

      // Save the file
      final directory = await getApplicationDocumentsDirectory();
      final compressedFilePath = '${directory.path}/$fileName.huff';
      final compressedFile = File(compressedFilePath);
      await compressedFile.writeAsBytes(finalBytes);

      final originalSize = text.length;
      final compressedSize = finalBytes.length;
      final ratio = (compressedSize / originalSize) * 100;

      setState(() {
        _status = 'Compression complete! Saved to:\n$compressedFilePath';
        _originalSize = '$originalSize bytes';
        _compressedSize = '$compressedSize bytes';
        _compressionRatio = '${ratio.toStringAsFixed(2)}%';
        _huffmanCodes = huffmanCodes;
      });
      _showSnackBar('File compressed and saved successfully!');

    } catch (e) {
      _showSnackBar('An error occurred during compression: $e', isError: true);
      setState(() => _status = 'Compression failed');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _decompressFile() async {
    _resetStats();
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['huff'],
      );
      if (result == null) return;

      final file = File(result.files.single.path!);
      final fileName = result.files.single.name.replaceFirst('.huff', '');

      setState(() {
        _isLoading = true;
        _status = 'Decompressing file...';
      });

      // Read the compressed file bytes
      final allBytes = await file.readAsBytes();
      final byteData = allBytes.buffer.asByteData();

      // Parse file format
      final headerLength = byteData.getInt32(0);
      final headerBytes = allBytes.sublist(4, 4 + headerLength);
      final header = jsonDecode(utf8.decode(headerBytes));

      final Map<String, String> huffmanCodes = Map<String, String>.from(header);

      final paddingBits = byteData.getUint8(4 + headerLength);
      final compressedBytes = allBytes.sublist(4 + headerLength + 1);

      final compressedContainer = CompressedData(compressedBytes, paddingBits);

      // Perform Huffman decoding
      final codec = HuffmanCodec();
      final decompressedText = codec.decode(compressedContainer, huffmanCodes);

      // Save the decompressed file
      final directory = await getApplicationDocumentsDirectory();
      final decompressedFilePath = '${directory.path}/${fileName}_decompressed.txt';
      final decompressedFile = File(decompressedFilePath);
      await decompressedFile.writeAsString(decompressedText);

      setState(() {
        _status = 'Decompression complete! Saved to:\n$decompressedFilePath';
      });
      _showSnackBar('File decompressed and saved successfully!');

    } catch (e) {
      _showSnackBar('An error occurred during decompression: $e', isError: true);
      setState(() => _status = 'Decompression failed. Invalid file format?');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.redAccent : Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Huffman File Compressor'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'A demonstration of lossless data compression using the Huffman coding algorithm.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: Colors.white70),
            ),
            const SizedBox(height: 32),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Expanded(child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _compressFile,
                  icon: const Icon(Icons.compress),
                  label: const Text('Compress'),
                )),
                const SizedBox(width: 16),
                Expanded(child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _decompressFile,
                  icon: const Icon(Icons.expand),
                  label: const Text('Decompress'),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.blueGrey),
                )),
              ],
            ),
            const SizedBox(height: 32),
            _isLoading
                ? const Center(child: CircularProgressIndicator())
                : Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Status', style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    Text(_status, style: const TextStyle(fontFamily: 'monospace')),
                    const Divider(height: 32),
                    _buildStatRow('Original Size:', _originalSize),
                    _buildStatRow('Compressed Size:', _compressedSize),
                    _buildStatRow('Compression Ratio:', _compressionRatio, isHighlight: true),
                    if (_huffmanCodes.isNotEmpty) ...[
                      const Divider(height: 32),
                      Text('Huffman Codes', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      _buildCodesTable(),
                    ]
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatRow(String label, String value, {bool isHighlight = false}) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white70)),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isHighlight ? Colors.tealAccent : Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCodesTable() {
    return Container(
      constraints: const BoxConstraints(maxHeight: 200),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey[700]!),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ListView(
        shrinkWrap: true,
        children: _huffmanCodes.entries.map((entry) {
          final char = entry.key == '\n' ? '\\n' : (entry.key == ' ' ? "' '" : entry.key);
          return ListTile(
            dense: true,
            title: Text("'$char'", style: const TextStyle(fontFamily: 'monospace')),
            trailing: Text(entry.value, style: const TextStyle(fontFamily: 'monospace', color: Colors.cyanAccent)),
          );
        }).toList(),
      ),
    );
  }
}


// --- Huffman Coding Logic ---

class _HuffmanNode {
  final String? char;
  final int frequency;
  _HuffmanNode? left;
  _HuffmanNode? right;

  _HuffmanNode(this.char, this.frequency, {this.left, this.right});

  bool get isLeaf => left == null && right == null;
}

/// A container for the compressed data and necessary padding info.
class CompressedData {
  final Uint8List data;
  final int paddingBits; // Number of bits added to the last byte

  CompressedData(this.data, this.paddingBits);
}

class HuffmanCodec {
  late Map<String, String> huffmanCodes;

  HuffmanCodec() {
    huffmanCodes = {};
  }

  /// Encodes a string using Huffman coding.
  CompressedData encode(String text) {
    // 1. Calculate character frequencies
    final frequencies = <String, int>{};
    for (int i = 0; i < text.length; i++) {
      frequencies[text[i]] = (frequencies[text[i]] ?? 0) + 1;
    }

    if (frequencies.isEmpty) {
      return CompressedData(Uint8List(0), 0);
    }
    if (frequencies.length == 1) {
      huffmanCodes[frequencies.keys.first] = '0';
      final bits = '0' * frequencies.values.first;
      return _packBits(bits);
    }


    // 2. Build the Huffman tree using a priority queue
    final priorityQueue = PriorityQueue<_HuffmanNode>(
            (a, b) => a.frequency.compareTo(b.frequency));

    frequencies.forEach((char, freq) {
      priorityQueue.add(_HuffmanNode(char, freq));
    });

    while (priorityQueue.length > 1) {
      final left = priorityQueue.removeFirst();
      final right = priorityQueue.removeFirst();
      final merged = _HuffmanNode(
        null,
        left.frequency + right.frequency,
        left: left,
        right: right,
      );
      priorityQueue.add(merged);
    }

    final root = priorityQueue.first;

    // 3. Generate Huffman codes by traversing the tree
    _generateCodes(root, '');

    // 4. Create the encoded bit string
    final encodedString = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      encodedString.write(huffmanCodes[text[i]]);
    }

    // 5. Pack the bit string into bytes
    return _packBits(encodedString.toString());
  }

  /// Decodes compressed data using the provided Huffman codes.
  String decode(CompressedData compressed, Map<String, String> codes) {
    if (compressed.data.isEmpty) return "";

    // Unpack bytes into a bit string
    final bits = StringBuffer();
    for (int i = 0; i < compressed.data.length; i++) {
      bits.write(compressed.data[i].toRadixString(2).padLeft(8, '0'));
    }

    // Remove padding
    String bitString = bits.toString();
    if (compressed.paddingBits > 0) {
      bitString = bitString.substring(0, bitString.length - compressed.paddingBits);
    }

    // Invert the codes map for efficient lookup
    final reversedCodes = {for (var e in codes.entries) e.value: e.key};

    final decoded = StringBuffer();
    String currentCode = "";

    for (int i = 0; i < bitString.length; i++) {
      currentCode += bitString[i];
      if (reversedCodes.containsKey(currentCode)) {
        decoded.write(reversedCodes[currentCode]);
        currentCode = "";
      }
    }

    return decoded.toString();
  }

  void _generateCodes(_HuffmanNode? node, String code) {
    if (node == null) return;
    if (node.isLeaf) {
      huffmanCodes[node.char!] = code.isEmpty ? '0' : code;
      return;
    }
    _generateCodes(node.left, '${code}0');
    _generateCodes(node.right, '${code}1');
  }

  CompressedData _packBits(String bits) {
    final bytes = <int>[];
    int paddingBits = 0;

    for (int i = 0; i < bits.length; i += 8) {
      if (i + 8 <= bits.length) {
        final byteString = bits.substring(i, i + 8);
        bytes.add(int.parse(byteString, radix: 2));
      } else {
        final remainingBits = bits.substring(i);
        paddingBits = 8 - remainingBits.length;
        final paddedByte = remainingBits.padRight(8, '0');
        bytes.add(int.parse(paddedByte, radix: 2));
      }
    }
    return CompressedData(Uint8List.fromList(bytes), paddingBits);
  }
}
