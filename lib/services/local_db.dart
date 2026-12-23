import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart' as ffi_web;
import 'package:path/path.dart';

class DBHelper {
  static final DBHelper instance = DBHelper._internal();
  static Database? _db;
  static Future<Database>? _openingDb;

  DBHelper._internal();

  Future<Database> get database async {
    if (_db != null) return _db!;
    final pendingOpen = _openingDb;
    if (pendingOpen != null) return pendingOpen;

    final opening = _initDB();
    _openingDb = opening;
    try {
      _db = await opening;
      return _db!;
    } catch (_) {
      _openingDb = null;
      rethrow;
    }
  }

  Future<Database> _initDB() async {
    if (kIsWeb) {
      databaseFactory = ffi_web.databaseFactoryFfiWeb;
    } else if (Platform.isWindows || Platform.isLinux) {
      ffi.sqfliteFfiInit();
      databaseFactory = ffi.databaseFactoryFfi;
    }

    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'closetmate.db');

    return await openDatabase(
      path,
      version: 10, // Removes the demo wardrobe items from earlier versions.
      onCreate: _onCreate,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE outfits ADD COLUMN name TEXT');
        }

        if (oldVersion < 3) {
          await db.execute('ALTER TABLE items ADD COLUMN brand TEXT');
          await db.execute('ALTER TABLE items ADD COLUMN size TEXT');
          await db.execute('ALTER TABLE items ADD COLUMN price TEXT');
          await db.execute('ALTER TABLE items ADD COLUMN tags TEXT');
          await db.execute('ALTER TABLE items ADD COLUMN colors TEXT');
          await db.execute('ALTER TABLE items ADD COLUMN private INTEGER');
          await db.execute('ALTER TABLE items ADD COLUMN datePurchased TEXT');
        }

        if (oldVersion < 4) {
          await db.execute('ALTER TABLE items ADD COLUMN mainCategory TEXT');
        }

        if (oldVersion < 6) {
          // Recreate outfits table: headPath → accessoriesPath
          await db.execute('''
            CREATE TABLE new_outfits (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT,
              accessoriesPath TEXT,
              topPath TEXT,
              bottomPath TEXT,
              shoesPath TEXT,
              bagPath TEXT
            )
          ''');

          // Try migrating from old schema — headPath may or may not exist
          try {
            await db.execute('''
              INSERT INTO new_outfits (id, name, accessoriesPath, topPath, bottomPath, shoesPath)
              SELECT id, name, headPath, topPath, bottomPath, shoesPath FROM outfits
            ''');
          } catch (_) {
            // headPath didn't exist, try without it
            await db.execute('''
              INSERT INTO new_outfits (id, name, topPath, bottomPath, shoesPath)
              SELECT id, name, topPath, bottomPath, shoesPath FROM outfits
            ''');
          }

          await db.execute('DROP TABLE outfits');
          await db.execute('ALTER TABLE new_outfits RENAME TO outfits');
        }

        // ✅ Plans table (saved only on this device)
        if (oldVersion < 8) {
          await _createPlansTable(db);
        }

        if (oldVersion < 9) {
          await db.execute('ALTER TABLE items ADD COLUMN season TEXT');
        }

        if (oldVersion < 10) {
          await _removeDemoItems(db);
        }

        // ✅ Only add bagPath if upgrading from version 6 that didn't have it
        if (oldVersion == 6) {
          try {
            await db.execute('ALTER TABLE outfits ADD COLUMN bagPath TEXT');
          } catch (e) {
            print('⚠️ bagPath may already exist: $e');
          }
        }
      },
    );
  }

  Future _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        imagePath TEXT,
        category TEXT,
        mainCategory TEXT,
        brand TEXT,
        size TEXT,
        price TEXT,
        tags TEXT,
        colors TEXT,
        season TEXT,
        private INTEGER,
        datePurchased TEXT
      )
    ''');

    // ✅ Fresh installs get bagPath from the start
    await db.execute('''
      CREATE TABLE outfits (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        accessoriesPath TEXT,
        topPath TEXT,
        bottomPath TEXT,
        shoesPath TEXT,
        bagPath TEXT
      )
    ''');

    await _createPlansTable(db);
  }

  Future<void> _createPlansTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS plans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT,
        outfitId INTEGER,
        outfitName TEXT,
        note TEXT
      )
    ''');
  }

  Future<void> _removeDemoItems(Database db) async {
    const demoItems = [
      ['White Cotton Tee', 'T-shirt', 'Tops', 'casual,everyday', '2024-01-15'],
      [
        'Black Oversized Hoodie',
        'Hoodie',
        'Tops',
        'comfort,winter',
        '2023-11-20',
      ],
      [
        'Blue Straight Jeans',
        'Jeans',
        'Bottoms',
        'denim,classic',
        '2024-02-10',
      ],
      ['Beige Chino Pants', 'Trouser', 'Bottoms', 'formal,work', '2024-03-05'],
      [
        'White Sneakers',
        'Sport Shoes',
        'Footwear',
        'running,casual',
        '2024-01-20',
      ],
      [
        'Brown Leather Boots',
        'Boots',
        'Footwear',
        'winter,formal',
        '2023-12-01',
      ],
      [
        'Patterned Silk Scarf',
        'Scarves',
        'Accessories',
        'accessory,formal',
        '2024-02-14',
      ],
      ['Navy Blue Tie', 'Ties', 'Accessories', 'formal,business', '2024-01-10'],
      ['Denim Jacket', 'Jackets', 'Outerwear', 'casual,spring', '2024-03-15'],
    ];

    for (final item in demoItems) {
      await db.delete(
        'items',
        where:
            'brand = ? AND category = ? AND mainCategory = ? AND tags = ? '
            'AND datePurchased = ? AND imagePath = ?',
        whereArgs: [...item, ''],
      );
    }
  }

  // 👕 ITEMS METHODS
  Future<int> addItem(Map<String, dynamic> item) async {
    try {
      final db = await database;
      return await db.insert('items', item);
    } catch (e) {
      print("❌ Failed to insert item: $e");
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> getItems() async {
    final db = await database;
    return await db.query('items');
  }

  Future<void> clearAllItems() async {
    final db = await database;
    await db.delete('items');
    print("🧺 All wardrobe items cleared");
  }

  Future<int> deleteItem(int id) async {
    final db = await database;
    return await db.delete('items', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateItem(Map<String, dynamic> item) async {
    try {
      final db = await database;
      final id = item['id'];
      final itemToUpdate = Map<String, dynamic>.from(item)..remove('id');

      final result = await db.update(
        'items',
        itemToUpdate,
        where: 'id = ?',
        whereArgs: [id],
      );

      if (result == 0) {
        print("❌ No item found with id: $id");
      } else {
        print("✅ Item updated successfully: $id");
      }
    } catch (e) {
      print("❌ Failed to update item: $e");
      rethrow;
    }
  }

  // 🧥 OUTFIT METHODS
  Future<int> addOutfit(Map<String, dynamic> outfit) async {
    final db = await database;
    return await db.insert('outfits', outfit);
  }

  Future<int> updateOutfit(int id, Map<String, dynamic> outfit) async {
    final db = await database;
    return await db.update('outfits', outfit, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getAllOutfits() async {
    final db = await database;
    return await db.query('outfits');
  }

  Future<void> clearAllOutfits() async {
    final db = await database;
    await db.delete('outfits');
    print("🧺 All outfits cleared");
  }

  Future<int> deleteOutfit(int id) async {
    final db = await database;
    return await db.delete('outfits', where: 'id = ?', whereArgs: [id]);
  }

  // 📅 PLAN METHODS (local only)
  Future<int> addPlan(Map<String, dynamic> plan) async {
    final db = await database;
    return await db.insert('plans', plan);
  }

  Future<List<Map<String, dynamic>>> getPlans() async {
    final db = await database;
    return await db.query('plans', orderBy: 'date ASC, id ASC');
  }

  Future<int> deletePlan(int id) async {
    final db = await database;
    return await db.delete('plans', where: 'id = ?', whereArgs: [id]);
  }

  // 📊 COUNTS
  Future<int> getItemCount() async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM items'),
        ) ??
        0;
  }

  Future<int> getOutfitCount() async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM outfits'),
        ) ??
        0;
  }
}
