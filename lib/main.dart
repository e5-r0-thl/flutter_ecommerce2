import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const ChefExpertApp());
}

class ChefExpertApp extends StatelessWidget {
  const ChefExpertApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Chef Expert',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0C1013),
        primaryColor: const Color(0xFFE67E22),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0C1013),
          elevation: 0,
          centerTitle: true,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      home: const MainNavigation(),
    );
  }
}

class FoodItem {
  final int id;
  final String name;
  final String image;
  final String category;
  final String description;
  final String? localImagePath;
  final double price;
  int quantity;
  bool isFavorite;

  FoodItem({
    required this.id,
    required this.name,
    required this.price,
    required this.image,
    required this.category,
    required this.description,
    this.localImagePath,
    this.quantity = 1,
    this.isFavorite = false,
  });

  factory FoodItem.fromApi(
    Map<String, dynamic> json, {
    String? localImagePath,
  }) {
    return FoodItem(
      id: json['id'],
      name: json['title'] ?? 'Unknown Product',
      price: (json['price'] ?? 0).toDouble(),
      image: json['thumbnail'] ?? '',
      category: json['category'] ?? 'Products',
      description: json['description'] ?? 'No description available',
      localImagePath: localImagePath,
    );
  }

  factory FoodItem.fromLocal(Map<String, dynamic> json) {
    return FoodItem(
      id: json['id'],
      name: json['name'],
      price: (json['price'] ?? 0).toDouble(),
      image: json['image'],
      category: json['category'],
      description: json['description'],
      localImagePath: json['localImagePath'],
      quantity: json['quantity'] ?? 1,
      isFavorite: json['isFavorite'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'price': price,
      'image': image,
      'category': category,
      'description': description,
      'localImagePath': localImagePath,
      'quantity': quantity,
      'isFavorite': isFavorite,
    };
  }

  FoodItem copyWith({
    int? quantity,
    bool? isFavorite,
  }) {
    return FoodItem(
      id: id,
      name: name,
      price: price,
      image: image,
      category: category,
      description: description,
      localImagePath: localImagePath,
      quantity: quantity ?? this.quantity,
      isFavorite: isFavorite ?? this.isFavorite,
    );
  }
}

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  final String apiUrl = 'https://dummyjson.com/products';

  int _selectedIndex = 0;
  bool _isLoading = true;
  bool _offlineMode = false;

  List<FoodItem> _allFoods = [];
  final List<FoodItem> _cart = [];

  @override
  void initState() {
    super.initState();
    _startApp();
  }

  Future<void> _startApp() async {
    await _loadCart();
    await _fetchProducts();
  }

  Future<String?> _saveImageToDevice(int id, String imageUrl) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/product_$id.jpg');

      if (await file.exists()) return file.path;

      final response = await http.get(Uri.parse(imageUrl));

      if (response.statusCode == 200) {
        await file.writeAsBytes(response.bodyBytes);
        return file.path;
      }
    } catch (_) {}

    return null;
  }

  Future<void> _fetchProducts() async {
    setState(() {
      _isLoading = true;
      _offlineMode = false;
    });

    try {
      final response = await http.get(Uri.parse(apiUrl));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List products = data['products'];

        final List<FoodItem> fetchedFoods = [];

        for (var item in products) {
          final imageUrl = item['thumbnail'] ?? '';
          final localPath = await _saveImageToDevice(item['id'], imageUrl);

          fetchedFoods.add(
            FoodItem.fromApi(item, localImagePath: localPath),
          );
        }

        await _mergeLocalState(fetchedFoods);

        setState(() {
          _allFoods = fetchedFoods;
          _offlineMode = false;
        });

        await _saveProducts();
      } else {
        await _loadSavedProducts();
      }
    } catch (_) {
      await _loadSavedProducts();
    }

    setState(() => _isLoading = false);
  }

  Future<void> _loadSavedProducts() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('saved_products');

    if (saved != null) {
      final List list = jsonDecode(saved);

      setState(() {
        _allFoods = list.map((e) => FoodItem.fromLocal(e)).toList();
        _offlineMode = true;
      });
    } else {
      setState(() {
        _allFoods = [];
        _offlineMode = true;
      });
    }
  }

  Future<void> _saveProducts() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(
      'saved_products',
      jsonEncode(_allFoods.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _mergeLocalState(List<FoodItem> freshFoods) async {
    final prefs = await SharedPreferences.getInstance();
    final favIds = prefs.getStringList('favorite_ids') ?? [];

    final savedProducts = prefs.getString('saved_products');
    List<FoodItem> oldFoods = [];

    if (savedProducts != null) {
      final List oldList = jsonDecode(savedProducts);
      oldFoods = oldList.map((e) => FoodItem.fromLocal(e)).toList();
    }

    for (int i = 0; i < freshFoods.length; i++) {
      final oldIndex = oldFoods.indexWhere((e) => e.id == freshFoods[i].id);

      freshFoods[i].isFavorite = favIds.contains(freshFoods[i].id.toString());

      if (oldIndex != -1 &&
          oldFoods[oldIndex].localImagePath != null &&
          File(oldFoods[oldIndex].localImagePath!).existsSync()) {
        freshFoods[i] = FoodItem(
          id: freshFoods[i].id,
          name: freshFoods[i].name,
          price: freshFoods[i].price,
          image: freshFoods[i].image,
          category: freshFoods[i].category,
          description: freshFoods[i].description,
          localImagePath: oldFoods[oldIndex].localImagePath,
          isFavorite: freshFoods[i].isFavorite,
        );
      }
    }
  }

  Future<void> _saveFavorites() async {
    final prefs = await SharedPreferences.getInstance();

    final favIds = _allFoods
        .where((food) => food.isFavorite)
        .map((food) => food.id.toString())
        .toList();

    await prefs.setStringList('favorite_ids', favIds);
    await _saveProducts();
  }

  Future<void> _toggleFavorite(FoodItem food) async {
    setState(() {
      food.isFavorite = !food.isFavorite;

      final foodIndex = _allFoods.indexWhere((e) => e.id == food.id);
      if (foodIndex != -1) {
        _allFoods[foodIndex].isFavorite = food.isFavorite;
      }

      final cartIndex = _cart.indexWhere((e) => e.id == food.id);
      if (cartIndex != -1) {
        _cart[cartIndex].isFavorite = food.isFavorite;
      }
    });

    await _saveFavorites();
    await _saveCart();
  }

  Future<void> _loadCart() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('cart_items');

    if (saved != null) {
      final List list = jsonDecode(saved);

      setState(() {
        _cart.clear();
        _cart.addAll(list.map((e) => FoodItem.fromLocal(e)).toList());
      });
    }
  }

  Future<void> _saveCart() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(
      'cart_items',
      jsonEncode(_cart.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _addToCart(FoodItem food) async {
    setState(() {
      final index = _cart.indexWhere((item) => item.id == food.id);

      if (index == -1) {
        _cart.add(food.copyWith(quantity: 1));
      } else {
        _cart[index].quantity++;
      }
    });

    await _saveCart();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Added to Cart!'),
          duration: Duration(seconds: 1),
        ),
      );
    }
  }

  Future<void> _increaseCart(FoodItem item) async {
    setState(() => item.quantity++);
    await _saveCart();
  }

  Future<void> _decreaseCart(FoodItem item) async {
    setState(() {
      if (item.quantity > 1) {
        item.quantity--;
      } else {
        _cart.removeWhere((e) => e.id == item.id);
      }
    });

    await _saveCart();
  }

  Future<void> _removeCart(FoodItem item) async {
    setState(() {
      _cart.removeWhere((e) => e.id == item.id);
    });

    await _saveCart();
  }

  Widget productImage(
    FoodItem food, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.cover,
  }) {
    if (food.localImagePath != null &&
        food.localImagePath!.isNotEmpty &&
        File(food.localImagePath!).existsSync()) {
      return Image.file(
        File(food.localImagePath!),
        width: width,
        height: height,
        fit: fit,
      );
    }

    return Image.network(
      food.image,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (context, error, stackTrace) {
        return Container(
          width: width,
          height: height,
          color: const Color(0xFF161B21),
          child: const Icon(Icons.image_not_supported),
        );
      },
    );
  }

  Widget _offlineBanner() {
    if (!_offlineMode) return const SizedBox();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      color: Colors.orange,
      child: const Text(
        'Offline mode - saved data',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildHome(),
      _buildCategory(),
      _buildFavorite(),
      _buildCart(),
    ];

    return Scaffold(
      body: pages[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
        selectedItemColor: const Color(0xFFE67E22),
        unselectedItemColor: Colors.white60,
        backgroundColor: const Color(0xFF161B21),
        type: BottomNavigationBarType.fixed,
        items: [
          const BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            label: 'Home',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.restaurant_menu),
            label: 'Menu',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.favorite_border),
            label: 'Favs',
          ),
          BottomNavigationBarItem(
            icon: Badge(
              label: Text('${_cart.length}'),
              isLabelVisible: _cart.isNotEmpty,
              child: const Icon(Icons.shopping_bag_outlined),
            ),
            label: 'Cart',
          ),
        ],
      ),
    );
  }

  Widget _buildHome() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFE67E22)),
      );
    }

    return RefreshIndicator(
      color: const Color(0xFFE67E22),
      onRefresh: _fetchProducts,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          _offlineBanner(),
          const SizedBox(height: 55),
          const Text(
            'CHEF EXPERT',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: Color(0xFFE67E22),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Cooking Together With The Expert',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 16),
          ),
          const SizedBox(height: 20),
          if (_allFoods.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 180),
              child: Center(child: Text('No products found')),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(15),
              itemCount: _allFoods.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.72,
              ),
              itemBuilder: (context, index) => _foodCard(_allFoods[index]),
            ),
        ],
      ),
    );
  }

  Widget _foodCard(FoodItem food) {
    return GestureDetector(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => _buildDetailsPage(food)),
        );
        setState(() {});
      },
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF161B21),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(18),
                ),
                child: productImage(
                  food,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
              child: Text(
                food.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '\$${food.price.toStringAsFixed(2)}',
                style: const TextStyle(
                  color: Color(0xFFE67E22),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 2, right: 2, bottom: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      food.isFavorite
                          ? Icons.favorite
                          : Icons.favorite_border,
                      color: Colors.red,
                    ),
                    onPressed: () => _toggleFavorite(food),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.add_shopping_cart,
                      color: Color(0xFFE67E22),
                    ),
                    onPressed: () => _addToCart(food),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategory() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFE67E22)),
      );
    }

    final cats = _allFoods.map((e) => e.category).toSet().toList();

    if (cats.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('OUR MENU')),
        body: RefreshIndicator(
          color: const Color(0xFFE67E22),
          onRefresh: _fetchProducts,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: const [
              SizedBox(height: 260),
              Center(child: Text('No products found')),
            ],
          ),
        ),
      );
    }

    return DefaultTabController(
      length: cats.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('OUR MENU'),
          bottom: TabBar(
            isScrollable: true,
            indicatorColor: const Color(0xFFE67E22),
            tabs: cats.map((e) => Tab(text: e)).toList(),
          ),
        ),
        body: Column(
          children: [
            _offlineBanner(),
            Expanded(
              child: TabBarView(
                children: cats.map((cat) {
                  final list = _allFoods.where((f) => f.category == cat).toList();

                  return RefreshIndicator(
                    color: const Color(0xFFE67E22),
                    onRefresh: _fetchProducts,
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(top: 10),
                      itemCount: list.length,
                      itemBuilder: (_, i) => _foodTile(list[i]),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _foodTile(FoodItem food) {
    return GestureDetector(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => _buildDetailsPage(food)),
        );
        setState(() {});
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF161B21),
          borderRadius: BorderRadius.circular(15),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: productImage(food, width: 80, height: 80),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    food.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    food.category,
                    style: const TextStyle(color: Color(0xFFE67E22)),
                  ),
                  Text('\$${food.price.toStringAsFixed(2)}'),
                ],
              ),
            ),
            IconButton(
              icon: Icon(
                food.isFavorite ? Icons.favorite : Icons.favorite_border,
                color: Colors.red,
              ),
              onPressed: () => _toggleFavorite(food),
            ),
            IconButton(
              icon: const Icon(
                Icons.add_shopping_cart,
                color: Color(0xFFE67E22),
              ),
              onPressed: () => _addToCart(food),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailsPage(FoodItem food) {
    return StatefulBuilder(
      builder: (context, setDetailState) {
        return Scaffold(
          appBar: AppBar(title: Text(food.name)),
          body: SingleChildScrollView(
            child: Column(
              children: [
                productImage(
                  food,
                  width: double.infinity,
                  height: 260,
                  fit: BoxFit.cover,
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        food.name,
                        style: const TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '\$${food.price.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 24,
                          color: Color(0xFFE67E22),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 15),
                      Text(
                        food.description,
                        style: const TextStyle(
                          fontSize: 16,
                          color: Colors.white70,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 30),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE67E22),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.all(15),
                              ),
                              onPressed: () => _addToCart(food),
                              icon: const Icon(Icons.add_shopping_cart),
                              label: const Text('Add to Cart'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          IconButton(
                            icon: Icon(
                              food.isFavorite
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              color: Colors.red,
                              size: 36,
                            ),
                            onPressed: () async {
                              await _toggleFavorite(food);
                              setDetailState(() {});
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFavorite() {
    final favs = _allFoods.where((f) => f.isFavorite).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('FAVORITES')),
      body: Column(
        children: [
          _offlineBanner(),
          Expanded(
            child: RefreshIndicator(
              color: const Color(0xFFE67E22),
              onRefresh: _fetchProducts,
              child: favs.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 260),
                        Center(child: Text('No favorites yet')),
                      ],
                    )
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: favs.map((e) => _foodTile(e)).toList(),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCart() {
    final total = _cart.fold<double>(
      0,
      (sum, item) => sum + (item.price * item.quantity),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('MY CART')),
      body: Column(
        children: [
          Expanded(
            child: _cart.isEmpty
                ? const Center(child: Text('Your cart is empty'))
                : ListView.builder(
                    padding: const EdgeInsets.only(top: 10),
                    itemCount: _cart.length,
                    itemBuilder: (_, i) {
                      final item = _cart[i];

                      return Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 7,
                        ),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF161B21),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: productImage(
                                item,
                                width: 70,
                                height: 70,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '\$${(item.price * item.quantity).toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      color: Color(0xFFE67E22),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              children: [
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.red,
                                  ),
                                  onPressed: () => _removeCart(item),
                                ),
                                Row(
                                  children: [
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                        Icons.remove_circle_outline,
                                        size: 21,
                                      ),
                                      onPressed: () => _decreaseCart(item),
                                    ),
                                    Text('${item.quantity}'),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                        Icons.add_circle_outline,
                                        size: 21,
                                        color: Color(0xFFE67E22),
                                      ),
                                      onPressed: () => _increaseCart(item),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: Color(0xFF161B21),
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Total:',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Text(
                  '\$${total.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 22,
                    color: Color(0xFFE67E22),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}