import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'build_info.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  late Future<PackageInfo> _packageInfo;

  @override
  void initState() {
    super.initState();
    _packageInfo = PackageInfo.fromPlatform();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('О программе')),
      body: FutureBuilder<PackageInfo>(
        future: _packageInfo,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(
              child: Text('Не удалось получить информацию о программе'),
            );
          }

          final info = snapshot.data!;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Icon(Icons.calendar_month, size: 72),
              const SizedBox(height: 16),
              const Center(
                child: Text(
                  'Сменный справочник',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 24),
              _infoTile('Платформа', switch (defaultTargetPlatform) {
                TargetPlatform.android => 'Android',
                TargetPlatform.linux => 'Linux',
                _ => 'Неизвестно',
              }),
              _infoTile('Автор', 'SergeiKirillov'),
              _infoTile('Версия', info.version),
              _infoTile('Номер сборки', info.buildNumber),
              _infoTile('Дата сборки', BuildInfo.date),
              _infoTile('Время сборки', BuildInfo.time),
            ],
          );
        },
      ),
    );
  }

  Widget _infoTile(String title, String value) {
    return ListTile(title: Text(title), subtitle: Text(value));
  }
}
