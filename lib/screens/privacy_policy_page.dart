import 'package:flutter/material.dart';

class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Політика приватності')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Ваші дані', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          const Text(
            'DevAlias зберігає локально налаштування гри, профіль, історію партій і кеш словника. Обліковий запис містить email, ім’я та захищений токен входу.',
          ),
          const SizedBox(height: 16),
          const Text(
            'За вашої дії «Синхронізувати дані» профіль та завершені партії надсилаються на сервер DevAlias. Пароль не зберігається у відкритому вигляді.',
          ),
          const SizedBox(height: 16),
          const Text(
            'Застосунок не продає дані. На головному екрані може показуватися рекламний банер Google AdMob. Перед публікацією застосунку буде використано ідентифікатор рекламного блоку власника застосунку. Ви можете вийти з акаунта на цьому пристрої у розділі «Обліковий запис».',
          ),
          const SizedBox(height: 16),
          const Text(
            'Для робочого сервера використовуйте HTTPS. Локальний HTTP у debug-режимі призначений лише для розробки.',
          ),
        ],
      ),
    ),
  );
}
