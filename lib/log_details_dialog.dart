import 'package:flutter/material.dart';

import 'models/log_entry.dart';


//Окно подробностей событий
class LogDetailsDialog extends StatelessWidget{
  final LogEntry log;
  
  const LogDetailsDialog({
    super.key,
    required this.log,
  });

  @override
  Widget build(BuildContext context){
    return AlertDialog(
      title: const Text('Подробности события'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Дата и время: ${log.date}'),
            const SizedBox(height: 8,),
            Text('Уровень: ${log.level}'),
            const SizedBox(height: 8,),
            Text('Категория: ${log.category}'),
            const SizedBox(height: 8,),
            Text('Сообщение: ${log.message}'),
            const SizedBox(height: 8,),
            const Text('Подробности:'),
            Text(
              log.details?.isNotEmpty == true
              ? log.details!
              : 'Нет дополнительных подробностей', 
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: ()=> Navigator.pop(context), 
          child: const Text('Закрыть')
        ),
      ],
    );
  }
}