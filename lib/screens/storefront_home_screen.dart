import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../features/auth/auth_controller.dart';
import '../models/checkout_voucher.dart';
import '../models/delivery_zone.dart';
import '../models/product_review.dart';
import '../services/bakery_service.dart';
import '../theme/theme.dart';
import '../widgets/gradient_button.dart';
import '../widgets/add_to_cart_button.dart';
import '../widgets/animated_cart_badge.dart';
import '../widgets/artisan_backdrop.dart';
import '../widgets/back_to_top_button.dart';
import '../widgets/bookmark_button.dart';
import '../widgets/checkout_voucher_selector.dart';
import '../widgets/floating_cart_dock.dart';
import '../widgets/liquid_action_menu.dart';
import '../widgets/millie_cat.dart';
import '../widgets/seek_search.dart';
import '../widgets/skeleton_loader_reveal.dart';
import '../widgets/star_rating.dart';
import '../widgets/status_pill.dart';
import '../widgets/success_check_dialog.dart';
import 'guest_order_tracker_screen.dart';

class StorefrontHomeScreen extends ConsumerStatefulWidget {
  const StorefrontHomeScreen({super.key});

  @override
  ConsumerState<StorefrontHomeScreen> createState() =>
      _StorefrontHomeScreenState();
}

class _StorefrontHomeScreenState extends ConsumerState<StorefrontHomeScreen> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  final _menuKey = GlobalKey();
  final _boxKey = GlobalKey();
  final _storyKey = GlobalKey();
  final Map<String, int> _cart = {};
  final ValueNotifier<int> _cartVersion = ValueNotifier<int>(0);
  final Set<String> _favorites = {};
  final ValueNotifier<int> _favoritesVersion = ValueNotifier<int>(0);
  final ValueNotifier<MillieCatEvent?> _millieEvents =
      ValueNotifier<MillieCatEvent?>(null);
  final Map<String, _StoreProduct> _customBoxProducts = {};
  final Map<String, List<String>> _customBoxFlavors = {};

  String _selectedCategory = 'All Treats';
  String _activeSection = 'Home';
  int _currentPage = 1;
  bool _searchOpen = false;
  String _searchQuery = '';
  bool _remoteMenuEnabled = false;
  bool _menuLoading = false;
  String? _menuError;

  static const _previewProducts = [
    _StoreProduct(
      id: 'double-chocolate',
      name: 'Double Chocolate Cookie',
      description:
          'A fudgy, soft-baked cookie packed with Belgian chocolate chunks.',
      category: 'Cookies',
      price: 45,
      image: 'assets/images/product_placeholder.jpg',
      tag: 'Bestseller',
    ),
    _StoreProduct(
      id: 'classic-cinnamon',
      name: 'Classic Cinnamon Roll',
      description:
          'Pillowy dough, fragrant cinnamon sugar, and a silky cream cheese glaze.',
      category: 'Cinnamon Rolls',
      price: 85,
      image: 'assets/images/hero.jpg',
      tag: 'Fresh today',
    ),
    _StoreProduct(
      id: 'biscoff-cheesecake',
      name: 'Biscoff Cheesecake',
      description: 'Creamy cheesecake swirled with caramelized cookie butter.',
      category: 'Cheesecakes',
      price: 140,
      image: 'assets/images/hero.jpg',
      tag: 'Limited',
    ),
    _StoreProduct(
      id: 'blueberry-muffin',
      name: 'Blueberry Streusel Muffin',
      description:
          'A tender, buttery muffin topped with berries and golden crumble.',
      category: 'Muffins',
      price: 75,
      image: 'assets/images/product_placeholder.jpg',
    ),
    _StoreProduct(
      id: 'ube-cream-cheese',
      name: 'Ube Cream Cheese Cookie',
      description: 'Chewy ube cookie with a soft, tangy cream cheese center.',
      category: 'Cookies',
      price: 55,
      image: 'assets/images/hero.jpg',
      tag: 'New',
    ),
    _StoreProduct(
      id: 'smores-lava',
      name: "S'mores Lava Cookie",
      description:
          'A rich chocolate cookie with toasted marshmallow and a gooey middle.',
      category: 'Cookies',
      price: 60,
      image: 'assets/images/product_placeholder.jpg',
    ),
  ];

  List<_StoreProduct> _products = _previewProducts;

  static const _favoritesPrefsKey = 'millie_favorite_product_ids';

  List<String> get _categoryOptions => [
        'All Treats',
        'Favorites',
        ...{for (final product in _products) product.category}.toList()..sort(),
      ];

  int get _cartCount =>
      _cart.values.fold(0, (total, quantity) => total + quantity);

  double get _subtotal => _cart.entries.fold(0.0, (total, entry) {
        final product = _lookupProduct(entry.key);
        return total + product.price * entry.value;
      });

  List<_StoreProduct> get _visibleProducts {
    final query = _searchQuery.trim().toLowerCase();
    return _products.where((product) {
      final matchesCategory = _selectedCategory == 'All Treats' ||
          (_selectedCategory == 'Favorites'
              ? _favorites.contains(product.id)
              : product.category.toLowerCase() ==
                  _selectedCategory.toLowerCase());
      final matchesSearch = query.isEmpty ||
          product.name.toLowerCase().contains(query) ||
          product.description.toLowerCase().contains(query) ||
          product.category.toLowerCase().contains(query);
      return matchesCategory && matchesSearch;
    }).toList();
  }

  _StoreProduct _productFor(String id) =>
      _products.firstWhere((product) => product.id == id);

  _StoreProduct _lookupProduct(String id) =>
      _customBoxProducts[id] ?? _productFor(id);

  @override
  void initState() {
    super.initState();
    _loadFavorites();
    _loadRemoteMenu();
  }

  Future<void> _loadFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_favoritesPrefsKey);
      if (!mounted || saved == null || saved.isEmpty) return;
      _favorites
        ..clear()
        ..addAll(saved);
      _favoritesVersion.value++;
      if (_selectedCategory == 'Favorites') setState(() {});
    } catch (_) {
      // Ignore storage errors in restricted/test environments.
    }
  }

  Future<void> _toggleFavorite(String productId) async {
    if (_favorites.contains(productId)) {
      _favorites.remove(productId);
    } else {
      _favorites.add(productId);
    }
    _favoritesVersion.value++;
    if (_selectedCategory == 'Favorites') {
      setState(() {});
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_favoritesPrefsKey, _favorites.toList());
    } catch (_) {
      // Best-effort persistence.
    }
  }

  Future<void> _loadRemoteMenu() async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) return;
    setState(() {
      _remoteMenuEnabled = true;
      _menuLoading = true;
      _menuError = null;
      _products = [];
    });
    try {
      final products = await service.fetchAvailableMenu();
      if (!mounted) return;
      setState(() {
        _products = products
            .map(
              (product) => _StoreProduct(
                id: product.id.toString(),
                name: product.name,
                description: product.description,
                category: product.category,
                price: product.price,
                ingredients: product.ingredients,
                image: service.resolveProductImage(product.imagePath) ??
                    'assets/images/product_placeholder.jpg',
              ),
            )
            .toList();
      });
    } catch (error) {
      if (mounted) setState(() => _menuError = friendlyServiceError(error));
    } finally {
      if (mounted) setState(() => _menuLoading = false);
    }
  }

  @override
  void dispose() {
    _cartVersion.dispose();
    _favoritesVersion.dispose();
    _millieEvents.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _scrollTo(GlobalKey key, {String? section}) {
    if (section != null) setState(() => _activeSection = section);
    final targetContext = key.currentContext;
    if (targetContext == null) return;
    Scrollable.ensureVisible(
      targetContext,
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeInOut,
      alignment: 0.04,
    );
  }

  void _scrollToTop() {
    setState(() => _activeSection = 'Home');
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeInOut,
    );
  }

  void _changeQuantity(String productId, int change) {
    final nextQuantity = (_cart[productId] ?? 0) + change;
    if (nextQuantity <= 0) {
      _cart.remove(productId);
    } else {
      _cart[productId] = nextQuantity;
    }
    _cartVersion.value++;
    if (change > 0 && _cartCount == 1) {
      _millieEvents.value = const MillieCatEvent(
        line: 'Just one? Whatever.',
      );
    } else if (change > 0 && _cartCount == 3) {
      _millieEvents.value = const MillieCatEvent(
        line: 'Finally, a real order. Took you long enough.',
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openSearch() {
    setState(() => _searchOpen = !_searchOpen);
    if (!_searchOpen) {
      _searchController.clear();
      setState(() {
        _searchQuery = '';
        _currentPage = 1;
      });
    }
  }

  void _updateSearchQuery(String value) {
    setState(() {
      _searchQuery = value;
      _currentPage = 1;
    });
  }

  void _goToMenuPage(int page) {
    setState(() => _currentPage = page);
    _scrollTo(_menuKey, section: 'Menu');
  }

  void _openProductDetail(_StoreProduct product) {
    final width = MediaQuery.sizeOf(context).width;
    Widget buildContent() => _ProductDetailModal(
          product: product,
          cartVersion: _cartVersion,
          favoritesVersion: _favoritesVersion,
          quantityOf: () => _cart[product.id] ?? 0,
          isFavoriteOf: () => _favorites.contains(product.id),
          onToggleFavorite: () => _toggleFavorite(product.id),
          onAdd: () => _changeQuantity(product.id, 1),
          onRemove: () => _changeQuantity(product.id, -1),
        );

    if (width >= 768) {
      showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: AppColors.card,
          surfaceTintColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(AppSpacing.xl),
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadius.modalAll,
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840, maxHeight: 620),
            child: buildContent(),
          ),
        ),
      );
    } else {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: AppColors.card,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        clipBehavior: Clip.antiAlias,
        builder: (_) => FractionallySizedBox(
          heightFactor: 0.88,
          child: buildContent(),
        ),
      );
    }
  }

  void _openCart() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, updateSheet) => _CartSheet(
          cart: Map.unmodifiable(_cart),
          productFor: _lookupProduct,
          subtotal: _subtotal,
          onQuantityChanged: (id, change) {
            _changeQuantity(id, change);
            updateSheet(() {});
          },
          onShop: () {
            Navigator.pop(context);
            _scrollTo(_menuKey, section: 'Menu');
          },
          onCheckout: () {
            Navigator.pop(context);
            _startCheckout();
          },
        ),
      ),
    );
  }

  void _openBoxBuilder() {
    var pieces = 5;
    final flavors = <String>{'Double Chocolate'};
    const flavorOptions = [
      'Double Chocolate',
      'Chocolate Chip',
      "S'mores",
      'Red Velvet w/ Cream Cheese',
      'Biscoff',
    ];
    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          title: const Text('Build Your Bakery Box'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose a box size and we’ll fill it with a delicious mix of our small-batch favorites.',
                style: AppText.muted,
              ),
              const SizedBox(height: AppSpacing.lg),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 5, label: Text('Box of 5 · ₱239')),
                  ButtonSegment(value: 6, label: Text('Box of 6 · ₱299')),
                ],
                selected: {pieces},
                onSelectionChanged: (selection) =>
                    updateDialog(() => pieces = selection.first),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Choose flavors',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: flavors.length >= pieces
                          ? const Color(0xFF2E6B47).withValues(alpha: 0.14)
                          : AppColors.surface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      flavors.length >= pieces
                          ? '${flavors.length} / $pieces · Full box!'
                          : '${flavors.length} / $pieces picked',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: flavors.length >= pieces
                                ? const Color(0xFF2E6B47)
                                : AppColors.accentDark,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 7,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: AppColors.accent.withValues(alpha: 0.15),
                      ),
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: (flavors.length / pieces).clamp(0.0, 1.0),
                        child: AnimatedContainer(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          decoration: BoxDecoration(
                            color: flavors.length >= pieces
                                ? const Color(0xFF2E6B47)
                                : AppColors.accent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final flavor in flavorOptions)
                    FilterChip(
                      label: Text(flavor),
                      selected: flavors.contains(flavor),
                      onSelected: (selected) => updateDialog(() {
                        if (selected) {
                          if (flavors.length < pieces) flavors.add(flavor);
                        } else if (flavors.length > 1) {
                          flavors.remove(flavor);
                        }
                      }),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Maybe later'),
            ),
            GradientButton(
              small: true,
              onPressed: () {
                final id = 'custom-box-$pieces';
                final price = pieces == 5 ? 239.0 : 299.0;
                _customBoxProducts[id] = _StoreProduct(
                  id: id,
                  name: 'Custom Bakery Box of $pieces',
                  description:
                      'A mix-and-match assortment chosen just for you.',
                  category: 'Cookie Box Specials',
                  price: price,
                  image: 'assets/images/product_placeholder.jpg',
                );
                _customBoxFlavors[id] = flavors.toList();
                _cart[id] = (_cart[id] ?? 0) + 1;
                _cartVersion.value++;
                Navigator.pop(dialogContext);
                _showMessage('Your custom box has been added to the cart.');
              },
              child: const Text('Add box'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startCheckout() async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null || !_remoteMenuEnabled) {
      _showMessage('Online ordering is not configured on this device.');
      return;
    }
    if (_menuError != null || _menuLoading) {
      _showMessage('Please refresh the menu before checking out.');
      return;
    }

    final items = <Map<String, dynamic>>[];
    final customBoxes = <Map<String, dynamic>>[];
    for (final entry in _cart.entries) {
      final productId = int.tryParse(entry.key);
      if (productId != null) {
        items.add({'product_id': productId, 'qty': entry.value});
        continue;
      }
      final boxPieces = int.tryParse(entry.key.replaceFirst('custom-box-', ''));
      final flavors = _customBoxFlavors[entry.key];
      if (boxPieces == null || flavors == null) {
        _showMessage('Please remove an outdated item and add it again.');
        return;
      }
      for (var count = 0; count < entry.value; count++) {
        customBoxes.add({'box_size': boxPieces, 'flavors': flavors});
      }
    }
    if (items.isEmpty && customBoxes.isEmpty) return;

    final snapshotItems = <Map<String, dynamic>>[];
    for (final entry in _cart.entries) {
      final product =
          _customBoxProducts[entry.key] ?? _productFor(entry.key);
      snapshotItems.add({
        'product_name': product.name,
        'quantity': entry.value,
        'price': product.price,
        'line_total': product.price * entry.value,
      });
    }

    final placedOrderId = await showDialog<int>(
      context: context,
      builder: (context) => _CheckoutDialog(
        service: service,
        items: items,
        customBoxes: customBoxes,
        snapshotItems: snapshotItems,
        subtotal: _subtotal,
        onPlaced: () {
          _cart.clear();
          _customBoxProducts.clear();
          _customBoxFlavors.clear();
          _cartVersion.value++;
        },
      ),
    );
    if (placedOrderId != null && mounted) {
      final signedIn = ref.read(authControllerProvider).isAuthenticated;
      _millieEvents.value = const MillieCatEvent(
        line: 'Order’s in. Now let me go back to sleep.',
        celebrate: true,
      );
      final viewOrders = await showOrderSuccessDialog(
        context,
        isAuthenticated: signedIn,
        orderId: placedOrderId,
      );
      if (viewOrders && mounted) {
        context.go(
          signedIn ? '/orders' : '/track-order?id=$placedOrderId',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= AppBreakpoints.desktop;
    final showWideNavigation = width >= 1120;

    return Scaffold(
      drawer: showWideNavigation ? null : _buildNavigationDrawer(auth),
      floatingActionButton: width < 768
          ? SeekSearch(
              controller: _searchController,
              onChanged: (value) {
                _updateSearchQuery(value);
                if (value.trim().isNotEmpty && _activeSection != 'Menu') {
                  _scrollTo(_menuKey, section: 'Menu');
                }
              },
              shutSize: 52,
              openWidth: math.min(width - 32, 300),
              alignment: Alignment.centerRight,
            )
          : null,
      appBar: AppBar(
        titleSpacing: showWideNavigation ? 20 : 0,
        flexibleSpace: showWideNavigation
            ? SafeArea(
                child: Center(
                  child: _NavigationLinks(
                    onHome: _scrollToTop,
                    onMenu: () => _scrollTo(_menuKey, section: 'Menu'),
                    onBox: () => _scrollTo(_boxKey, section: 'Bakery Box'),
                    onStory: () => _scrollTo(_storyKey, section: 'Our Story'),
                    activeSection: _activeSection,
                  ),
                ),
              )
            : null,
        title: Semantics(
          button: true,
          label: "Millie's Munchies home",
          child: InkWell(
            onTap: _scrollToTop,
            borderRadius: AppRadius.inputAll,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 4,
              ),
              child: Image.asset(
                'assets/images/logo.png',
                height: 42,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
        actions: [
          if (width >= 768)
            IconButton(
              tooltip: _searchOpen ? 'Close search' : 'Search treats',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: _openSearch,
              icon: Icon(_searchOpen ? Icons.close : Icons.search),
            ),
          if (auth.isAuthenticated && auth.isCustomer)
            IconButton(
              tooltip: 'My Orders',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: () => context.push('/orders'),
              icon: const Icon(Icons.receipt_long_outlined),
            )
          else if (!auth.isAuthenticated)
            IconButton(
              tooltip: 'Track order ticket',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: () => context.push('/track-order'),
              icon: const Icon(Icons.confirmation_number_outlined),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: ValueListenableBuilder<int>(
              valueListenable: _cartVersion,
              builder: (context, _, __) => Semantics(
                value: _cartCount > 0
                    ? '$_cartCount ${_cartCount == 1 ? 'item' : 'items'} in cart'
                    : 'Cart empty',
                child: IconButton(
                  tooltip: 'Open cart',
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: _openCart,
                  icon: AnimatedCartBadge(
                    count: _cartCount,
                    child: const Icon(Icons.shopping_bag_outlined),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 2, right: 16),
            child: !auth.isAuthenticated
                ? (isDesktop
                    ? GradientButton(
                        small: true,
                        onPressed: () => context.push('/login'),
                        child: const Text('Login'),
                      )
                    : IconButton(
                        tooltip: 'Login',
                        onPressed: () => context.push('/login'),
                        icon: const Icon(Icons.person_outline),
                      ))
                : PopupMenuButton<String>(
                    tooltip: 'Account (${auth.role.label})',
                    onSelected: (value) async {
                      if (value == 'staff') context.push('/staff/orders');
                      if (value == 'admin') context.push('/admin');
                      if (value == 'menu') context.push('/staff/menu');
                      if (value == 'orders') context.push('/orders');
                      if (value == 'settings') context.push('/settings');
                      if (value == 'logout') {
                        await ref
                            .read(authControllerProvider.notifier)
                            .signOut();
                        if (context.mounted) {
                          _showMessage('Signed out.');
                        }
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        enabled: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              auth.profile?.username ?? 'Account',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 4),
                            StatusPill(auth.role.label),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      if (auth.role == UserRole.staff)
                        const PopupMenuItem(
                          value: 'staff',
                          child: Text('Order operations'),
                        ),
                      if (auth.role == UserRole.staff)
                        const PopupMenuItem(
                          value: 'menu',
                          child: Text('Manage menu'),
                        ),
                      if (auth.profile?.isAdmin ?? false)
                        const PopupMenuItem(
                          value: 'admin',
                          child: Text('Admin operations'),
                        ),
                      if (auth.isCustomer)
                        const PopupMenuItem(
                          value: 'orders',
                          child: Text('My Orders'),
                        ),
                      if (auth.isCustomer)
                        const PopupMenuItem(
                          value: 'settings',
                          child: Text('Profile & Settings'),
                        ),
                      const PopupMenuItem(
                        value: 'logout',
                        child: Text('Sign Out'),
                      ),
                    ],
                    child: width < 480
                        ? Semantics(
                            button: true,
                            label: 'Account menu (${auth.role.label})',
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.line),
                              ),
                              child: const Icon(
                                Icons.person_outline,
                                size: 20,
                                color: AppColors.text,
                              ),
                            ),
                          )
                        : Chip(
                            avatar: const Icon(Icons.person, size: 16),
                            label: Text(
                              showWideNavigation
                                  ? '${auth.profile?.username ?? 'Account'} (${auth.role.label})'
                                  : auth.role.label,
                            ),
                          ),
                  ),
          ),
        ],
      ),
      body: ArtisanBackdrop(
        child: Stack(
          children: [
            RepaintBoundary(
            child: SingleChildScrollView(
              controller: _scrollController,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: Padding(
                    padding:
                        EdgeInsets.symmetric(horizontal: width < 600 ? 16 : 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (width >= 768 && _searchOpen) _buildSearchField(),
                        _buildHero(isDesktop),
                        _buildMenu(width),
                        _buildBoxBanner(),
                        _buildStory(),
                        _buildFooter(width),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: ValueListenableBuilder<int>(
              valueListenable: _cartVersion,
              builder: (context, _, __) => MillieCatOverlay(
                eventNotifier: _millieEvents,
                avoidRightMargin: width < 768 ? 76 : 74,
                floorBottom: _cartCount > 0 ? 84 : 10,
              ),
            ),
          ),
          Positioned(
            left: width < 768 ? 16 : 0,
            right: width < 768 ? 78 : 0,
            bottom: 16,
            child: Align(
              alignment:
                  width < 768 ? Alignment.bottomLeft : Alignment.bottomCenter,
              child: ValueListenableBuilder<int>(
                valueListenable: _cartVersion,
                builder: (context, _, __) => FloatingCartDock(
                  itemCount: _cartCount,
                  subtotal: _subtotal,
                  compact: width < 768,
                  onViewBag: _openCart,
                  onCheckout: _startCheckout,
                ),
              ),
            ),
          ),
          Positioned(
            right: width < 768 ? 18 : 24,
            bottom: width < 768 ? 82 : 20,
            child: BackToTopButton(
              scrollController: _scrollController,
              onPressed: _scrollToTop,
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildNavigationDrawer(AuthSessionState auth) {
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Image.asset('assets/images/logo.png', height: 48),
            ),
            const Divider(),
            _DrawerLink(label: 'Home', onTap: _scrollToTop),
            _DrawerLink(
                label: 'Menu',
                onTap: () => _scrollTo(_menuKey, section: 'Menu')),
            _DrawerLink(
                label: 'Build Your Own Box',
                onTap: () => _scrollTo(_boxKey, section: 'Bakery Box')),
            _DrawerLink(
                label: 'Our Story',
                onTap: () => _scrollTo(_storyKey, section: 'Our Story')),
            if (auth.role == UserRole.staff)
              _DrawerLink(
                label: 'Order operations',
                onTap: () => context.push('/staff/orders'),
              ),
            if (auth.role == UserRole.staff)
              _DrawerLink(
                label: 'Manage menu',
                onTap: () => context.push('/staff/menu'),
              ),
            if (auth.profile?.isAdmin ?? false)
              _DrawerLink(
                label: 'Admin operations',
                onTap: () => context.push('/admin'),
              ),
            const Divider(),
            if (!auth.isAuthenticated) ...[
              _DrawerLink(
                label: 'Track Order',
                onTap: () => context.push('/track-order'),
              ),
              _DrawerLink(
                label: 'Login / Sign Up',
                onTap: () => context.push('/login'),
              ),
            ] else ...[
              if (auth.isCustomer) ...[
                _DrawerLink(
                  label: 'My Orders',
                  onTap: () => context.push('/orders'),
                ),
                _DrawerLink(
                  label: 'Profile & Settings',
                  onTap: () => context.push('/settings'),
                ),
              ],
              _DrawerLink(
                label: 'Sign Out (${auth.profile?.username ?? 'Account'})',
                onTap: () async {
                  await ref.read(authControllerProvider.notifier).signOut();
                  if (mounted) _showMessage('Signed out.');
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: TextField(
        controller: _searchController,
        onChanged: _updateSearchQuery,
        decoration: InputDecoration(
          hintText: 'Search cookies, rolls, muffins...',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: IconButton(
            tooltip: 'Clear search',
            onPressed: () {
              _searchController.clear();
              _updateSearchQuery('');
            },
            icon: const Icon(Icons.close),
          ),
        ),
      ),
    );
  }

  Widget _buildHero(bool isDesktop) {
    return Container(
      margin:
          const EdgeInsets.only(top: AppSpacing.xl, bottom: AppSpacing.section),
      padding: EdgeInsets.all(isDesktop ? 40 : 24),
      decoration: BoxDecoration(
        gradient: AppGradients.hero,
        borderRadius: AppRadius.modalAll,
        border: Border.all(color: AppColors.line),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final split = constraints.maxWidth >= AppBreakpoints.split;
          final copy = _buildHeroCopy(isDesktop);
          final image = _buildHeroImage();
          if (!split) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [copy, const SizedBox(height: AppSpacing.xl), image],
            );
          }
          return Row(
            children: [
              Expanded(flex: 11, child: copy),
              const SizedBox(width: 36),
              Expanded(flex: 9, child: image),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeroCopy(bool isDesktop) {
    final headlineSize = isDesktop ? 46.0 : 34.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StaggeredEntrance(
          delayMs: 0,
          child: Text(
            'Handcrafted Treats,\nWorth Every Bite',
            style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontSize: headlineSize,
                  height: 1.1,
                  letterSpacing: -0.5,
                ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _StaggeredEntrance(
          delayMs: 100,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Text(
              'Small-batch cookies, cinnamon rolls, muffins, and cheesecakes — baked fresh to order and delivered to your door.',
              style: AppText.muted.copyWith(fontSize: 15, height: 1.6),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        _StaggeredEntrance(
          delayMs: 200,
          child: Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GradientButton(
                icon: Icons.arrow_downward_rounded,
                onPressed: () => _scrollTo(_menuKey, section: 'Menu'),
                child: const Text('Order Now'),
              ),
              OutlinedButton(
                onPressed: () => _scrollTo(_boxKey, section: 'Bakery Box'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                  shape: const StadiumBorder(),
                  side: BorderSide(
                    color: AppColors.accent.withValues(alpha: 0.45),
                    width: 1.25,
                  ),
                  foregroundColor: AppColors.text,
                  textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                child: const Text('Build Your Own Box'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        const _StaggeredEntrance(
          delayMs: 300,
          child: Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              _TrustItem(
                icon: Icons.bakery_dining,
                label: 'Freshly Baked Daily',
              ),
              _TrustItem(
                icon: Icons.local_dining_outlined,
                label: 'Small-Batch Recipes',
              ),
              _TrustItem(
                icon: Icons.delivery_dining,
                label: 'Same-Day Local Delivery',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeroImage() {
    return _StaggeredEntrance(
      delayMs: 150,
      child: ClipRRect(
        borderRadius: AppRadius.modalAll,
        child: SizedBox(
          height: 390,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'assets/images/hero.jpg',
                fit: BoxFit.cover,
                cacheWidth: 1200,
              ),
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: AppRadius.modalAll,
                    border: Border.all(
                      color: Colors.black.withValues(alpha: 0.08),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 18,
              right: 18,
              bottom: 18,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: BoxDecoration(
                  color: AppColors.card.withValues(alpha: 0.92),
                  borderRadius: AppRadius.cardAll,
                  border:
                      Border.all(color: Colors.white.withValues(alpha: 0.8)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(
                        color: AppColors.surface,
                        shape: BoxShape.circle,
                      ),
                      child:
                          const Icon(Icons.favorite, color: AppColors.accent),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Bestseller',
                              style: AppText.tag.copyWith(fontSize: 11)),
                          const SizedBox(height: 3),
                          Text(
                            'Double Chocolate Chunk',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.cardName,
                          ),
                        ],
                      ),
                    ),
                    Text(_money(45), style: AppText.price),
                  ],
                ),
              ),
            ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenu(double width) {
    final columns = width > 1200
        ? 4
        : width > 900
            ? 3
            : width > 600
                ? 2
                : width > 390
                    ? 2
                    : 1;
    final pageSize = width >= 768 ? 8 : 6;
    final allVisible = _visibleProducts;
    final totalCount = allVisible.length;
    final totalPages = math.max(1, (totalCount / pageSize).ceil());
    final safePage = _currentPage.clamp(1, totalPages);
    final startIndex = (safePage - 1) * pageSize;
    final endIndex = math.min(startIndex + pageSize, totalCount);
    final pageProducts = totalCount == 0
        ? const <_StoreProduct>[]
        : allVisible.sublist(startIndex, endIndex);

    return Container(
      key: _menuKey,
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        children: [
          const _SectionHeading(
            title: 'Our Freshly Baked Menu',
            subtitle:
                'A little something lovely, made fresh in our kitchen every day.',
          ),
          const SizedBox(height: AppSpacing.xl),
          Center(
            child: LiquidActionMenu(
              triggerKey: const ValueKey('category-menu-trigger'),
              activeLabel: _selectedCategory,
              activeIcon: _categoryIcon(_selectedCategory),
              items: [
                for (final category in _categoryOptions)
                  LiquidActionItem(
                    id: category,
                    label: category,
                    icon: _categoryIcon(category),
                    selected: _selectedCategory == category,
                    onSelect: () => setState(() {
                      _selectedCategory = category;
                      _currentPage = 1;
                    }),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          SkeletonLoaderReveal(
            isLoading: _menuLoading,
            skeleton: MenuSkeletonGrid(
              columns: columns,
              itemCount: pageSize,
              cardExtent: width < 600 ? 325 : 395,
            ),
            child: _menuError != null
                ? Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      children: [
                        Text(_menuError!, textAlign: TextAlign.center),
                        const SizedBox(height: AppSpacing.md),
                        OutlinedButton(
                          onPressed: _loadRemoteMenu,
                          child: const Text('Refresh menu'),
                        ),
                      ],
                    ),
                  )
                : totalCount == 0
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xxl,
                        ),
                        child: Column(
                          children: [
                            if (_selectedCategory == 'Favorites') ...[
                              const Icon(
                                Icons.bookmark_border_rounded,
                                size: 36,
                                color: AppColors.muted,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                'No saved treats yet. Tap the bookmark on any treat to save it here.',
                                style: AppText.muted,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              OutlinedButton(
                                onPressed: () => setState(() {
                                  _selectedCategory = 'All Treats';
                                  _currentPage = 1;
                                }),
                                child: const Text('Browse All Treats'),
                              ),
                            ] else
                              Text(
                                _remoteMenuEnabled
                                    ? 'Our menu is being refreshed. Please check back soon.'
                                    : 'No treats found. Try another search or category.',
                                style: AppText.muted,
                                textAlign: TextAlign.center,
                              ),
                          ],
                        ),
                      )
                    : Column(
                        children: [
                          GridView.builder(
                            key: ValueKey(
                              'menu-$_selectedCategory-$_searchQuery-p$safePage',
                            ),
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: pageProducts.length,
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: columns,
                              crossAxisSpacing:
                                  width < 600 ? AppSpacing.sm : AppSpacing.lg,
                              mainAxisSpacing:
                                  width < 600 ? AppSpacing.sm : AppSpacing.lg,
                              mainAxisExtent: width < 600 ? 325 : 395,
                            ),
                            itemBuilder: (context, index) {
                              final product = pageProducts[index];
                              return RepaintBoundary(
                                child: ValueListenableBuilder<int>(
                                  valueListenable: _cartVersion,
                                  builder: (context, _, __) =>
                                      ValueListenableBuilder<int>(
                                    valueListenable: _favoritesVersion,
                                    builder: (context, _, __) => _ProductCard(
                                      product: product,
                                      quantity: _cart[product.id] ?? 0,
                                      isFavorite:
                                          _favorites.contains(product.id),
                                      onToggleFavorite: () =>
                                          _toggleFavorite(product.id),
                                      onAdd: () =>
                                          _changeQuantity(product.id, 1),
                                      onRemove: () =>
                                          _changeQuantity(product.id, -1),
                                      onOpenDetail: () =>
                                          _openProductDetail(product),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          if (totalPages > 1) ...[
                            const SizedBox(height: AppSpacing.xl),
                            _MenuPaginationBar(
                              currentPage: safePage,
                              totalPages: totalPages,
                              startItem: startIndex + 1,
                              endItem: endIndex,
                              totalItems: totalCount,
                              onPageChanged: _goToMenuPage,
                            ),
                          ],
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  IconData _categoryIcon(String category) {
    final lower = category.toLowerCase();
    if (lower == 'all treats') return Icons.grid_view_rounded;
    if (lower == 'favorites') return Icons.bookmark_rounded;
    if (lower.contains('box') || lower.contains('sampler')) {
      return Icons.inventory_2_outlined;
    }
    if (lower.contains('cookie')) return Icons.cookie_outlined;
    if (lower.contains('roll') || lower.contains('cinnamon')) {
      return Icons.bakery_dining_outlined;
    }
    if (lower.contains('muffin') || lower.contains('cupcake')) {
      return Icons.cake_outlined;
    }
    if (lower.contains('cheese')) return Icons.pie_chart_outline_rounded;
    return Icons.local_dining_outlined;
  }

  Widget _buildBoxBanner() {
    return Container(
      key: _boxKey,
      margin: const EdgeInsets.only(bottom: AppSpacing.section),
      padding: const EdgeInsets.all(32),
      decoration: const BoxDecoration(
        color: AppColors.accentDark,
        borderRadius: AppRadius.modalAll,
        boxShadow: AppShadows.md,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked = constraints.maxWidth < AppBreakpoints.split;
          final copy = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'A BOX FULL OF YOUR FAVORITES',
                style:
                    AppText.tag.copyWith(color: AppColors.gold, fontSize: 11),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Build Your Own\nBakery Box',
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      color: AppColors.onDark,
                      fontSize: 34,
                    ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Mix and match cookies, rolls, and more. Choose a box of 6 or 12, then make it yours.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.onDark.withValues(alpha: 0.84),
                    ),
              ),
            ],
          );
          final button = FilledButton.icon(
            onPressed: _openBoxBuilder,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.card,
              foregroundColor: AppColors.text,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(
                horizontal: 22,
                vertical: 14,
              ),
              shape: const StadiumBorder(),
              elevation: 0,
            ),
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: Text(
              'Customize Your Box',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: AppColors.text,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [copy, const SizedBox(height: AppSpacing.xl), button],
            );
          }
          return Row(
            children: [
              Expanded(child: copy),
              const SizedBox(width: AppSpacing.xl),
              button,
            ],
          );
        },
      ),
    );
  }

  Widget _buildStory() {
    const features = [
      _Feature(
        icon: Icons.bakery_dining_outlined,
        title: 'Small-Batch Quality',
        body:
            'Real butter, Belgian couverture chocolate, and zero preservatives. Just honest, lovely ingredients.',
      ),
      _Feature(
        icon: Icons.local_fire_department_outlined,
        title: 'Baked to Order',
        body:
            'Never sitting on shelves. Each batch is baked fresh so your treats arrive warm, soft, and at their best.',
      ),
      _Feature(
        icon: Icons.card_giftcard_outlined,
        title: 'Gifts Made Personal',
        body:
            'Hand-packed gift and event boxes, finished with a handwritten note for someone special.',
      ),
    ];

    Widget manifesto(bool wide) => Container(
          padding: EdgeInsets.all(wide ? AppSpacing.xxl : AppSpacing.xl),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.modal),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Our Story',
                style: AppText.muted.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'A Little More Love\nin Every Bite',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      height: 1.15,
                    ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'What started as late-night test batches for family and friends grew into Millie’s Munchies — a homegrown kitchen obsessed with chewy centers, crisp edges, and generous fillings.',
                style: AppText.muted.copyWith(
                  fontSize: 14,
                  height: 1.65,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              const Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  _StoryTag(label: 'Real Butter'),
                  _StoryTag(label: 'Belgian Chocolate'),
                  _StoryTag(label: 'Zero Preservatives'),
                ],
              ),
            ],
          ),
        );

    Widget pillars() => Column(
          children: [
            for (var index = 0; index < features.length; index++) ...[
              _EditorialPillarRow(
                number: '0${index + 1}',
                feature: features[index],
              ),
              if (index != features.length - 1)
                const Divider(color: AppColors.line, height: 1),
            ],
          ],
        );

    return Container(
      key: _storyKey,
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 840;
          if (!wide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                manifesto(false),
                const SizedBox(height: AppSpacing.xl),
                pillars(),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(flex: 5, child: manifesto(true)),
              const SizedBox(width: AppSpacing.xxl),
              Expanded(flex: 6, child: pillars()),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openFaqModal() async {
    const faqs = [
      (
        q: 'How does delivery and pickup work?',
        a: 'We bake fresh daily from 9:00 AM – 6:00 PM. Choose your preferred delivery slot or local pickup time right at checkout.'
      ),
      (
        q: 'How should I store and reheat my treats?',
        a: 'Cookies and crinkles stay soft for up to 3 days in an airtight container at room temp (or 1 week chilled). Warm for 10–15 seconds in the microwave for a gooey center. Burnt Basque Cheesecake is best served chilled.'
      ),
      (
        q: 'Can I mix flavors in a Bakery Box?',
        a: 'Yes! Use the Build Your Own Box banner to pick a 5-piece or 6-piece box and mix any of our signature cookie flavors.'
      ),
      (
        q: 'What allergens are in your kitchen?',
        a: 'Our treats contain wheat, eggs, and dairy, and are baked in a kitchen that handles nuts and chocolate. Tap any treat card to see its full ingredient list.'
      ),
    ];

    Widget content(BuildContext ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Frequently Asked Questions',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Close FAQs',
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Quick answers on freshness, delivery, and custom boxes.',
              style: AppText.muted.copyWith(fontSize: 13),
            ),
            const SizedBox(height: AppSpacing.md),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final item in faqs)
                      Theme(
                        data: Theme.of(ctx)
                            .copyWith(dividerColor: AppColors.line),
                        child: ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: const EdgeInsets.only(
                            bottom: AppSpacing.md,
                          ),
                          title: Text(
                            item.q,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                item.a,
                                style: AppText.muted.copyWith(
                                  fontSize: 13,
                                  height: 1.55,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );

    final isWide = MediaQuery.sizeOf(context).width >= 680;
    if (isWide) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.modal),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 580),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: content(ctx),
            ),
          ),
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: content(ctx),
          ),
        ),
      );
    }
  }

  Future<void> _launchExternalUri(String rawUrl) async {
    final uri = Uri.parse(rawUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _buildFooter(double width) {
    final isMobile = width < 600;
    return Container(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 24 : 48,
        AppSpacing.xxl,
        isMobile ? 24 : 48,
        96,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 760;
              final brand = _FooterColumn(
                children: [
                  Image.asset('assets/images/logo.png',
                      height: 46, alignment: Alignment.centerLeft),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Small-batch, big-hearted treats baked fresh in the Philippines.',
                    style: AppText.muted.copyWith(fontSize: 13, height: 1.5),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  const Row(
                    children: [
                      _SocialButton(
                        label: 'Instagram',
                        icon: Icons.camera_alt_outlined,
                        url: AppConfig.instagramUrl,
                      ),
                      _SocialButton(
                        label: 'Facebook',
                        icon: Icons.facebook_rounded,
                        url: AppConfig.facebookUrl,
                      ),
                      _SocialButton(
                        label: 'TikTok',
                        icon: Icons.music_note_rounded,
                        url: AppConfig.tiktokUrl,
                      ),
                    ],
                  ),
                ],
              );
              final links = _FooterColumn(
                title: 'Quick Links',
                children: [
                  _FooterLink(
                    'Menu',
                    () => _scrollTo(_menuKey, section: 'Menu'),
                  ),
                  _FooterLink(
                    'Build a Box',
                    () => _scrollTo(_boxKey, section: 'Bakery Box'),
                  ),
                  _FooterLink(
                    ref.read(authControllerProvider).isAuthenticated
                        ? 'My Orders'
                        : 'Track Order',
                    () => context.push(
                      ref.read(authControllerProvider).isAuthenticated
                          ? '/orders'
                          : '/track-order',
                    ),
                  ),
                  _FooterLink(
                    'FAQs',
                    _openFaqModal,
                  ),
                ],
              );
              final details = _FooterColumn(
                title: 'Visit & Say Hello',
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Text(
                      'Open daily · 9:00 AM – 6:00 PM',
                      style: AppText.muted.copyWith(fontSize: 13),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Text(
                      'Local pickup & same-day delivery',
                      style: AppText.muted.copyWith(fontSize: 13),
                    ),
                  ),
                  _FooterLink(
                    AppConfig.phoneDisplay,
                    () => _launchExternalUri('tel:${AppConfig.phoneTel}'),
                  ),
                  _FooterLink(
                    AppConfig.email,
                    () => _launchExternalUri('mailto:${AppConfig.email}'),
                  ),
                ],
              );
              if (stacked) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    brand,
                    const SizedBox(height: AppSpacing.xl),
                    links,
                    const SizedBox(height: AppSpacing.xl),
                    details,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: brand),
                  const SizedBox(width: 32),
                  Expanded(flex: 3, child: links),
                  const SizedBox(width: 32),
                  Expanded(flex: 4, child: details),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.xl),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          Text(
            '© 2026 Millie’s Munchies Artisan Bakery',
            style: AppText.muted.copyWith(fontSize: 12),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  String _money(num amount) => _formatMoney(amount.toDouble());

  static String _formatMoney(double amount) => NumberFormat.currency(
        locale: 'en_PH',
        symbol: AppConfig.currencySymbol,
        decimalDigits: amount % 1 == 0 ? 0 : 2,
      ).format(amount);
}

class _StoreProduct {
  const _StoreProduct({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.price,
    required this.image,
    this.ingredients = const [],
    this.tag,
  });

  final String id;
  final String name;
  final String description;
  final String category;
  final double price;
  final String image;
  final List<String> ingredients;
  final String? tag;
}

final Set<String> _failedProductImageUrls = <String>{};

Widget _productImage(
  String image, {
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
  int cacheWidth = 640,
}) {
  Widget assetFallback() => Image.asset(
        'assets/images/product_placeholder.jpg',
        width: width,
        height: height,
        cacheWidth: cacheWidth,
        fit: fit,
        gaplessPlayback: true,
      );

  if ((image.startsWith('http://') || image.startsWith('https://')) &&
      !_failedProductImageUrls.contains(image)) {
    return ColoredBox(
      color: AppColors.surface,
      child: Image.network(
        image,
        width: width,
        height: height,
        cacheWidth: cacheWidth,
        fit: fit,
        gaplessPlayback: true,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return const _ImageShimmerPlaceholder();
        },
        errorBuilder: (_, __, ___) {
          _failedProductImageUrls.add(image);
          return assetFallback();
        },
      ),
    );
  }
  return ColoredBox(
    color: AppColors.surface,
    child: Image.asset(
      image.startsWith('http://') || image.startsWith('https://')
          ? 'assets/images/product_placeholder.jpg'
          : image,
      width: width,
      height: height,
      cacheWidth: cacheWidth,
      fit: fit,
      gaplessPlayback: true,
    ),
  );
}

class _ImageShimmerPlaceholder extends StatefulWidget {
  const _ImageShimmerPlaceholder();

  @override
  State<_ImageShimmerPlaceholder> createState() =>
      _ImageShimmerPlaceholderState();
}

class _ImageShimmerPlaceholderState extends State<_ImageShimmerPlaceholder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) => ColoredBox(
        color: Color.lerp(
          AppColors.surface,
          AppColors.accent.withValues(alpha: 0.14),
          _controller.value,
        )!,
      ),
    );
  }
}

class _ProductCard extends StatefulWidget {
  const _ProductCard({
    required this.product,
    required this.quantity,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onAdd,
    required this.onRemove,
    required this.onOpenDetail,
  });

  final _StoreProduct product;
  final int quantity;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onAdd;
  final VoidCallback onRemove;
  final VoidCallback onOpenDetail;

  @override
  State<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<_ProductCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Card(
        elevation: _hovering ? 3 : 0,
        shadowColor: AppColors.text.withValues(alpha: 0.14),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.cardAll,
          side: BorderSide(
            color: _hovering
                ? AppColors.accent.withValues(alpha: 0.42)
                : AppColors.line,
          ),
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 10,
                child: InkWell(
                  onTap: widget.onOpenDetail,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedScale(
                        scale: (_hovering && !reduceMotion) ? 1.045 : 1,
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 240),
                        curve: Curves.easeOut,
                        child: _productImage(product.image),
                      ),
                      IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: Colors.black.withValues(alpha: 0.08),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (product.tag != null)
                        Positioned(
                          left: 12,
                          top: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.card.withValues(alpha: 0.94),
                              borderRadius: AppRadius.pill,
                            ),
                            child: Text(
                              product.tag!,
                              style: AppText.tag
                                  .copyWith(fontSize: 10.5, letterSpacing: 0),
                            ),
                          ),
                        ),
                      Positioned(
                        right: 6,
                        top: 6,
                        child: BookmarkButton(
                          saved: widget.isFavorite,
                          onToggle: widget.onToggleFavorite,
                          itemLabel: product.name,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 12,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: widget.onOpenDetail,
                        child: Text(
                          product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.cardName.copyWith(fontSize: 15),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        product.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(fontSize: 11.5),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      InkWell(
                        onTap: widget.onOpenDetail,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Details & reviews',
                                style: AppText.tag.copyWith(
                                  letterSpacing: 0,
                                  color: AppColors.accent,
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: 14,
                                color: AppColors.accent,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _StorefrontHomeScreenState._formatMoney(
                                  product.price),
                              style: AppText.price.copyWith(fontSize: 16),
                            ),
                          ),
                          AddToCartButton(
                            quantity: widget.quantity,
                            onAdd: widget.onAdd,
                            onRemove: widget.onRemove,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
    );
  }
}

/// Spacious responsive Product Detail Modal:
/// - Desktop (>= 768px): 2-column centered dialog (large photo left, scrollable
///   details + ingredients + reviews + pinned AddToCart bar right).
/// - Mobile (< 768px): smooth bottom sheet with hero photo, scrollable content,
///   and pinned AddToCart footer.
class _ProductDetailModal extends ConsumerStatefulWidget {
  const _ProductDetailModal({
    required this.product,
    required this.cartVersion,
    required this.favoritesVersion,
    required this.quantityOf,
    required this.isFavoriteOf,
    required this.onToggleFavorite,
    required this.onAdd,
    required this.onRemove,
  });

  final _StoreProduct product;
  final ValueNotifier<int> cartVersion;
  final ValueNotifier<int> favoritesVersion;
  final int Function() quantityOf;
  final bool Function() isFavoriteOf;
  final VoidCallback onToggleFavorite;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  ConsumerState<_ProductDetailModal> createState() =>
      _ProductDetailModalState();
}

class _ProductDetailModalState extends ConsumerState<_ProductDetailModal> {
  final _reviewComment = TextEditingController();
  bool _reviewsLoading = false;
  bool _submittingReview = false;
  String? _reviewError;
  List<ProductReview> _reviews = const [];
  int _reviewRating = 5;

  @override
  void initState() {
    super.initState();
    _loadReviews();
  }

  @override
  void dispose() {
    _reviewComment.dispose();
    super.dispose();
  }

  double get _averageRating {
    if (_reviews.isEmpty) return 0;
    return _reviews.fold<int>(0, (total, review) => total + review.rating) /
        _reviews.length;
  }

  Future<void> _loadReviews() async {
    final productId = int.tryParse(widget.product.id);
    final service = ref.read(bakeryServiceProvider);
    if (productId == null || service == null) {
      setState(() => _reviewError = 'Reviews are unavailable for this item.');
      return;
    }
    setState(() {
      _reviewsLoading = true;
      _reviewError = null;
    });
    try {
      final reviews = await service.fetchProductReviews(productId);
      if (!mounted) return;
      final mine = reviews.where((review) => review.isMine);
      final myReview = mine.isEmpty ? null : mine.first;
      setState(() {
        _reviews = reviews;
        _reviewsLoading = false;
        if (myReview != null) {
          _reviewRating = myReview.rating;
          _reviewComment.text = myReview.comment;
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _reviewsLoading = false;
          _reviewError = friendlyServiceError(error);
        });
      }
    }
  }

  Future<void> _submitReview() async {
    final productId = int.tryParse(widget.product.id);
    final service = ref.read(bakeryServiceProvider);
    if (productId == null || service == null) return;
    setState(() {
      _submittingReview = true;
      _reviewError = null;
    });
    try {
      await service.saveProductReview(
        productId: productId,
        rating: _reviewRating,
        comment: _reviewComment.text,
      );
      await _loadReviews();
    } catch (error) {
      if (mounted) setState(() => _reviewError = friendlyServiceError(error));
    } finally {
      if (mounted) setState(() => _submittingReview = false);
    }
  }

  Widget _buildPhotoPane({required bool wide}) {
    final product = widget.product;
    return Stack(
      fit: StackFit.expand,
      children: [
        _productImage(product.image),
        if (product.tag != null)
          Positioned(
            left: 14,
            top: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.card.withValues(alpha: 0.94),
                borderRadius: AppRadius.pill,
              ),
              child: Text(
                product.tag!,
                style: AppText.tag.copyWith(fontSize: 11, letterSpacing: 0),
              ),
            ),
          ),
        Positioned(
          right: wide ? 10 : 54,
          top: 10,
          child: ValueListenableBuilder<int>(
            valueListenable: widget.favoritesVersion,
            builder: (_, __, ___) => BookmarkButton(
              saved: widget.isFavoriteOf(),
              onToggle: widget.onToggleFavorite,
              itemLabel: product.name,
            ),
          ),
        ),
        if (!wide)
          Positioned(
            right: 10,
            top: 10,
            child: Tooltip(
              message: 'Close',
              child: Material(
                color: AppColors.card.withValues(alpha: 0.92),
                shape: const CircleBorder(),
                elevation: 2,
                child: InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  customBorder: const CircleBorder(),
                  child: const SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(Icons.close_rounded, size: 20),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDetailsPane({required bool wide}) {
    final product = widget.product;
    final auth = ref.watch(authControllerProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            wide ? AppSpacing.lg : AppSpacing.md,
            wide ? AppSpacing.md : AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.category.toUpperCase(),
                      style: AppText.tag.copyWith(
                        fontSize: 10.5,
                        color: AppColors.accent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      product.name,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
              ),
              if (wide)
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  product.description,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.muted,
                        height: 1.5,
                      ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Ingredients used',
                  style: AppText.tag.copyWith(letterSpacing: 0),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (product.ingredients.isEmpty)
                  Text(
                    'Ingredients not listed',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final ingredient in product.ingredients)
                        DecoratedBox(
                          decoration: const BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: AppRadius.pill,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            child: Text(
                              ingredient,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                    ],
                  ),
                const Divider(height: AppSpacing.xl),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Customer reviews (${_reviews.length})',
                        style: AppText.tag.copyWith(letterSpacing: 0),
                      ),
                    ),
                    if (_reviews.isNotEmpty)
                      Text(
                        '${_averageRating.toStringAsFixed(1)} ★',
                        style: AppText.muted.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                if (_reviewsLoading)
                  const LinearProgressIndicator()
                else if (_reviewError != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _loadReviews,
                      child: Text(_reviewError!),
                    ),
                  )
                else if (_reviews.isEmpty)
                  Text(
                    'No reviews yet. Be the first to share what you think!',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.muted,
                        ),
                  )
                else
                  for (final review in _reviews)
                    Container(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: AppColors.surface.withValues(alpha: 0.6),
                        borderRadius: AppRadius.inputAll,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${review.username} · ${List.filled(review.rating, '★').join()}',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          if (review.comment.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              review.comment,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                const SizedBox(height: AppSpacing.md),
                if (auth.isAuthenticated) ...[
                  Text(
                    _reviews.any((review) => review.isMine)
                        ? 'Update your review'
                        : 'Leave a review',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      StarRating(
                        value: _reviewRating,
                        size: 24,
                        disabled: _submittingReview,
                        onValueChange: (rating) =>
                            setState(() => _reviewRating = rating),
                      ),
                      const Spacer(),
                      FilledButton.tonal(
                        onPressed: _submittingReview ? null : _submitReview,
                        child: _submittingReview
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Save'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _reviewComment,
                    maxLength: 300,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Your review (optional)',
                      isDense: true,
                    ),
                  ),
                ] else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        context.push('/login?redirect=%2F');
                      },
                      child: const Text('Log in to leave a review'),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: AppColors.card,
            border: Border(
              top: BorderSide(color: AppColors.accent.withValues(alpha: 0.14)),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Price',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppColors.muted,
                          ),
                    ),
                    Text(
                      _StorefrontHomeScreenState._formatMoney(product.price),
                      style: AppText.price.copyWith(fontSize: 20),
                    ),
                  ],
                ),
              ),
              ValueListenableBuilder<int>(
                valueListenable: widget.cartVersion,
                builder: (_, __, ___) => AddToCartButton(
                  quantity: widget.quantityOf(),
                  onAdd: widget.onAdd,
                  onRemove: widget.onRemove,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 660;
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 5, child: _buildPhotoPane(wide: true)),
              Expanded(flex: 6, child: _buildDetailsPane(wide: true)),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: 220, child: _buildPhotoPane(wide: false)),
            Expanded(child: _buildDetailsPane(wide: false)),
          ],
        );
      },
    );
  }
}

class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({
    required this.quantity,
    required this.onAdd,
    required this.onRemove,
  });

  final int quantity;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return AddToCartButton(
      quantity: quantity,
      onAdd: onAdd,
      onRemove: onRemove,
    );
  }
}

class _CartSheet extends StatelessWidget {
  const _CartSheet({
    required this.cart,
    required this.productFor,
    required this.subtotal,
    required this.onQuantityChanged,
    required this.onShop,
    required this.onCheckout,
  });

  final Map<String, int> cart;
  final _StoreProduct Function(String) productFor;
  final double subtotal;
  final void Function(String, int) onQuantityChanged;
  final VoidCallback onShop;
  final VoidCallback onCheckout;

  @override
  Widget build(BuildContext context) {
    final entries = cart.entries.toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(
          24, 8, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Your Basket',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.md),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.shopping_bag_outlined,
                              size: 42, color: AppColors.gold),
                          const SizedBox(height: AppSpacing.md),
                          Text('Your basket is waiting for something sweet.',
                              style: AppText.muted),
                          const SizedBox(height: AppSpacing.lg),
                          OutlinedButton(
                              onPressed: onShop,
                              child: const Text('Explore the menu')),
                        ],
                      ),
                    )
                  : ListView.separated(
                      itemCount: entries.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        final product = productFor(entry.key);
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.sm),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: AppRadius.inputAll,
                                child: _productImage(
                                  product.image,
                                  width: 64,
                                  height: 64,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(product.name, style: AppText.cardName),
                                    const SizedBox(height: 4),
                                    Text(
                                      _StorefrontHomeScreenState._formatMoney(
                                          product.price),
                                      style:
                                          AppText.price.copyWith(fontSize: 14),
                                    ),
                                  ],
                                ),
                              ),
                              _QuantityStepper(
                                quantity: entry.value,
                                onAdd: () => onQuantityChanged(entry.key, 1),
                                onRemove: () =>
                                    onQuantityChanged(entry.key, -1),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Subtotal',
                      style: Theme.of(context).textTheme.titleMedium),
                  Text(
                    _StorefrontHomeScreenState._formatMoney(subtotal),
                    style: AppText.price,
                  ),
                ],
              ),
            ),
            GradientButton(
              expand: true,
              onPressed: entries.isEmpty ? null : onCheckout,
              child: const Text('Continue to Checkout'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavigationLinks extends StatelessWidget {
  const _NavigationLinks({
    required this.onHome,
    required this.onMenu,
    required this.onBox,
    required this.onStory,
    required this.activeSection,
  });

  final VoidCallback onHome;
  final VoidCallback onMenu;
  final VoidCallback onBox;
  final VoidCallback onStory;
  final String activeSection;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        _NavLink('Home', active: activeSection == 'Home', onTap: onHome),
        _NavLink('Menu', active: activeSection == 'Menu', onTap: onMenu),
        _NavLink('Bakery Box',
            active: activeSection == 'Bakery Box', onTap: onBox),
        _NavLink('Our Story',
            active: activeSection == 'Our Story', onTap: onStory),
      ],
    );
  }
}

class _NavLink extends StatelessWidget {
  const _NavLink(this.label, {required this.onTap, required this.active});

  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: active ? AppColors.accent : AppColors.text,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontSize: 11,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              )),
    );
  }
}

class _DrawerLink extends StatelessWidget {
  const _DrawerLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(label),
      onTap: () {
        Navigator.pop(context);
        onTap();
      },
    );
  }
}

class _TrustItem extends StatelessWidget {
  const _TrustItem({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.accent),
        const SizedBox(width: 5),
        Text(label,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(fontSize: 10.5)),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style:
              Theme.of(context).textTheme.headlineLarge?.copyWith(fontSize: 32),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: AppText.muted.copyWith(fontSize: 13.5),
        ),
      ],
    );
  }
}

class _Feature {
  const _Feature({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;
}

class _StoryTag extends StatelessWidget {
  const _StoryTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.line),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.text,
          ),
        ),
      );
}

class _EditorialPillarRow extends StatelessWidget {
  const _EditorialPillarRow({
    required this.number,
    required this.feature,
  });

  final String number;
  final _Feature feature;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.line),
              ),
              child: Icon(feature.icon, color: AppColors.accent, size: 22),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        number,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.accent,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          feature.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    feature.body,
                    style: AppText.muted.copyWith(fontSize: 13, height: 1.55),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _FooterColumn extends StatelessWidget {
  const _FooterColumn({this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Text(title!, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.md),
        ],
        ...children,
      ],
    );
  }
}

class _FooterLink extends StatelessWidget {
  const _FooterLink(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: AppText.muted.copyWith(
                fontSize: 13,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.line,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({
    required this.label,
    required this.icon,
    required this.url,
  });

  final String label;
  final IconData icon;
  final String url;

  Future<void> _launch() async {
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw StateError('Could not launch $url');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Open Millie’s Munchies on $label',
      child: IconButton(
        tooltip: label,
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        onPressed: _launch,
        icon: Icon(icon, color: AppColors.accent),
      ),
    );
  }
}

class _CheckoutDialog extends ConsumerStatefulWidget {
  const _CheckoutDialog({
    required this.service,
    required this.items,
    required this.customBoxes,
    required this.snapshotItems,
    required this.subtotal,
    required this.onPlaced,
  });

  final BakeryService service;
  final List<Map<String, dynamic>> items;
  final List<Map<String, dynamic>> customBoxes;
  final List<Map<String, dynamic>> snapshotItems;
  final double subtotal;
  final VoidCallback onPlaced;

  @override
  ConsumerState<_CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends ConsumerState<_CheckoutDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _address;
  late final TextEditingController _notes;
  late DateTime _deliveryDate;
  String? _deliveryTime;
  List<String> _deliverySlots = const [];
  List<DeliveryZone> _deliveryZones = const [];
  String _pickupInstructions = 'Please collect your order from the bakery.';
  String _fulfillmentMethod = 'delivery';
  int? _selectedDeliveryZoneId;
  CheckoutVoucher? _selectedVoucher;
  String _paymentMethod = 'cash';
  static const _paymentMethods = {
    'cash': 'Cash',
    'ewallet': 'E-wallet',
    'card': 'Card',
  };
  bool _loadingSlots = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(authControllerProvider);
    _name = TextEditingController(text: auth.profile?.username ?? '');
    _phone = TextEditingController(text: auth.profile?.phone ?? '');
    _email = TextEditingController(
      text: auth.profile?.email.isNotEmpty == true
          ? auth.profile!.email
          : auth.user?.email ?? '',
    );
    _address = TextEditingController(text: auth.profile?.address ?? '');
    _notes = TextEditingController();
    _deliveryDate = DateTime.now().add(const Duration(days: 2));
    if (_deliveryDate.weekday == DateTime.sunday) {
      _deliveryDate = _deliveryDate.add(const Duration(days: 1));
    }
    _loadFulfillmentOptions();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _loadFulfillmentOptions() async {
    try {
      final results = await Future.wait([
        widget.service.fetchDeliverySlots(),
        widget.service.fetchDeliveryZones(),
        widget.service.fetchPickupInstructions(),
      ]);
      if (!mounted) return;
      final slots = results[0] as List<String>;
      final zones = results[1] as List<DeliveryZone>;
      setState(() {
        _deliverySlots = slots;
        _deliveryTime = slots.isEmpty ? null : slots.first;
        _deliveryZones = zones;
        _selectedDeliveryZoneId = zones.isEmpty ? null : zones.first.id;
        _pickupInstructions = results[2] as String;
        if (zones.isEmpty) _fulfillmentMethod = 'pickup';
        _loadingSlots = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingSlots = false;
        _error = friendlyServiceError(error);
      });
    }
  }

  Future<void> _selectDate() async {
    final today = DateTime.now();
    final firstDate = DateTime(today.year, today.month, today.day)
        .add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: _deliveryDate,
      firstDate: firstDate,
      lastDate: firstDate.add(const Duration(days: 29)),
      selectableDayPredicate: (date) => date.weekday != DateTime.sunday,
    );
    if (date != null) setState(() => _deliveryDate = date);
  }

  Future<void> _placeOrder() async {
    if (_deliverySlots.isEmpty || _deliveryTime == null) {
      setState(() => _error = 'No pickup or delivery times are available yet.');
      return;
    }
    if (_fulfillmentMethod == 'delivery' && _selectedDeliveryZoneId == null) {
      setState(() => _error = 'Choose a delivery area to continue.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final auth = ref.read(authControllerProvider);
      final selectedZone = _deliveryZones
          .where((z) => z.id == _selectedDeliveryZoneId)
          .firstOrNull;
      final deliveryFeeVal =
          _fulfillmentMethod == 'delivery' ? (selectedZone?.fee ?? 0.0) : 0.0;
      final discountVal = auth.isAuthenticated
          ? (_selectedVoucher?.discountFor(
                widget.subtotal,
                deliveryFee: deliveryFeeVal,
              ) ??
              0.0)
          : 0.0;
      final orderTotal = (widget.subtotal + deliveryFeeVal - discountVal)
          .clamp(0, double.infinity)
          .toDouble();
      final orderId = await widget.service.placeOrder(
        items: widget.items,
        customBoxes: widget.customBoxes,
        customerName: _name.text,
        customerPhone: _phone.text.trim(),
        customerAddress: _fulfillmentMethod == 'pickup'
            ? _pickupInstructions
            : _address.text.trim(),
        deliveryDate: DateFormat('yyyy-MM-dd').format(_deliveryDate),
        deliveryTime: _deliveryTime!,
        paymentMethod: _paymentMethod,
        customerEmail: _email.text.trim(),
        deliveryNotes: _notes.text.trim(),
        voucherCode: _selectedVoucher?.code,
        fulfillmentMethod: _fulfillmentMethod,
        deliveryZoneId: _selectedDeliveryZoneId,
      );
      if (!auth.isAuthenticated) {
        await saveRecentGuestOrder(
          orderId: orderId,
          contact: _phone.text.trim().isNotEmpty
              ? _phone.text.trim()
              : _email.text.trim(),
          customerName: _name.text.trim(),
          total: orderTotal,
          fulfillmentMethod: _fulfillmentMethod,
          deliveryZoneName: selectedZone?.name,
          customerAddress: _address.text.trim(),
          deliveryDate: DateFormat('yyyy-MM-dd').format(_deliveryDate),
          deliveryTime: _deliveryTime,
          items: widget.snapshotItems,
        );
      }
      widget.onPlaced();
      if (mounted) Navigator.pop(context, orderId);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = friendlyServiceError(error);
          _submitting = false;
        });
      }
    }
  }

  void _prefillProfile(AuthSessionState auth) {
    final profile = auth.profile;
    if (profile == null) return;
    if (_name.text.trim().isEmpty) _name.text = profile.username;
    if (_phone.text.trim().isEmpty) _phone.text = profile.phone ?? '';
    if (_email.text.trim().isEmpty) {
      _email.text =
          profile.email.isNotEmpty ? profile.email : auth.user?.email ?? '';
    }
    if (_address.text.trim().isEmpty) _address.text = profile.address ?? '';
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthSessionState>(authControllerProvider, (_, next) {
      if (next.isAuthenticated) _prefillProfile(next);
    });
    final auth = ref.watch(authControllerProvider);
    final deliveryFee = _selectedDeliveryFee;
    final discount = _selectedVoucher?.discountFor(
          widget.subtotal,
          deliveryFee: deliveryFee,
        ) ??
        0;
    final total = widget.subtotal + deliveryFee - discount;

    return AlertDialog(
      title: const Text('A few details for your order'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Please enter your name.'
                      : null,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Mobile number'),
                  validator: (value) {
                    final phone = value?.trim() ?? '';
                    final digits = phone.replaceAll(RegExp(r'\D'), '');
                    if (phone.isEmpty) return 'Please enter your phone number.';
                    if (!RegExp(r'^[+0-9][0-9\s()-]{6,39}$').hasMatch(phone) ||
                        digits.length < 7 ||
                        digits.length > 15) {
                      return 'Enter a valid phone number.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email address (optional)',
                  ),
                  validator: (value) {
                    final email = value?.trim() ?? '';
                    if (email.isNotEmpty &&
                        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch(email)) {
                      return 'Enter a valid email address.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                RadioGroup<String>(
                  groupValue: _fulfillmentMethod,
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _fulfillmentMethod = value;
                      if (value != 'delivery' &&
                          _selectedVoucher?.type ==
                              CheckoutVoucherType.freeDelivery) {
                        _selectedVoucher = null;
                      }
                    });
                  },
                  child: const Row(
                    children: [
                      Expanded(
                        child: RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          value: 'delivery',
                          title: Text('Delivery'),
                        ),
                      ),
                      Expanded(
                        child: RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          value: 'pickup',
                          title: Text('Pickup'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_fulfillmentMethod == 'delivery') ...[
                  if (_deliveryZones.isEmpty)
                    Text(
                      'No delivery areas are configured. Select pickup to continue.',
                      style: AppText.muted,
                    )
                  else
                    DropdownButtonFormField<int>(
                      initialValue: _selectedDeliveryZoneId,
                      decoration:
                          const InputDecoration(labelText: 'Delivery area'),
                      items: _deliveryZones
                          .map((zone) => DropdownMenuItem(
                                value: zone.id,
                                child: Text(
                                  '${zone.name} · ${_StorefrontHomeScreenState._formatMoney(zone.fee)}',
                                ),
                              ))
                          .toList(),
                      validator: (value) =>
                          value == null ? 'Choose a delivery area.' : null,
                      onChanged: (value) {
                        setState(() {
                          _selectedDeliveryZoneId = value;
                          if (_selectedVoucher?.type ==
                              CheckoutVoucherType.freeDelivery) {
                            _selectedVoucher = null;
                          }
                        });
                      },
                    ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _address,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Delivery address',
                    ),
                    validator: (value) {
                      final address = value?.trim() ?? '';
                      if (address.length < 10) {
                        return 'Please enter a complete delivery address.';
                      }
                      if (address.length > 255) {
                        return 'Address must be 255 characters or fewer.';
                      }
                      return null;
                    },
                  ),
                ] else
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.storefront_outlined),
                    title: const Text('Pickup instructions'),
                    subtitle: Text(_pickupInstructions),
                  ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _notes,
                  maxLength: 255,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Order notes (optional)',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (_loadingSlots)
                  const LinearProgressIndicator()
                else if (_deliverySlots.isEmpty)
                  const Text('No delivery times are available.')
                else
                  DropdownButtonFormField<String>(
                    initialValue: _deliveryTime,
                    decoration: InputDecoration(
                      labelText: _fulfillmentMethod == 'pickup'
                          ? 'Requested pickup time'
                          : 'Requested delivery time',
                    ),
                    items: _deliverySlots
                        .map((slot) => DropdownMenuItem(
                              value: slot,
                              child: Text(slot),
                            ))
                        .toList(),
                    validator: (value) => value == null
                        ? 'Choose a requested delivery time.'
                        : null,
                    onChanged: _submitting
                        ? null
                        : (value) => setState(() => _deliveryTime = value),
                  ),
                const SizedBox(height: AppSpacing.md),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: const Text('Requested date'),
                  subtitle: Text(
                      DateFormat('EEE, MMM d, yyyy').format(_deliveryDate)),
                  trailing: const Icon(Icons.edit_calendar_outlined),
                  onTap: _submitting ? null : _selectDate,
                ),
                DropdownButtonFormField<String>(
                  initialValue: _paymentMethod,
                  decoration: const InputDecoration(
                    labelText: 'Payment method',
                  ),
                  items: _paymentMethods.entries
                      .map((method) => DropdownMenuItem(
                            value: method.key,
                            child: Text(method.value),
                          ))
                      .toList(),
                  onChanged: _submitting
                      ? null
                      : (method) {
                          if (method != null) {
                            setState(() => _paymentMethod = method);
                          }
                        },
                ),
                const SizedBox(height: AppSpacing.md),
                CheckoutVoucherSelector(
                  key: ValueKey(auth.user?.id ?? 'guest-vouchers'),
                  service: widget.service,
                  userId: auth.isAuthenticated ? auth.user?.id : null,
                  subtotal: widget.subtotal,
                  deliveryFee: deliveryFee,
                  fulfillmentMethod: _fulfillmentMethod,
                  deliveryZoneId: _selectedDeliveryZoneId,
                  selectedVoucher: _selectedVoucher,
                  onChanged: (voucher) =>
                      setState(() => _selectedVoucher = voucher),
                ),
                const SizedBox(height: AppSpacing.md),
                _CheckoutTotalSummary(
                  subtotal: widget.subtotal,
                  deliveryFee: deliveryFee,
                  discount: discount,
                  total: total,
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _error!,
                      style: const TextStyle(color: AppColors.danger),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context, false),
          child: const Text('Keep shopping'),
        ),
        FilledButton(
          onPressed: _submitting ||
                  _loadingSlots ||
                  _deliverySlots.isEmpty ||
                  (_fulfillmentMethod == 'delivery' &&
                      _selectedDeliveryZoneId == null)
              ? null
              : _placeOrder,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Place order'),
        ),
      ],
    );
  }

  double get _selectedDeliveryFee {
    for (final zone in _deliveryZones) {
      if (zone.id == _selectedDeliveryZoneId && zone.isActive) return zone.fee;
    }
    return 0;
  }
}

class _CheckoutTotalSummary extends StatelessWidget {
  const _CheckoutTotalSummary({
    required this.subtotal,
    required this.deliveryFee,
    required this.discount,
    required this.total,
  });

  final double subtotal;
  final double deliveryFee;
  final double discount;
  final double total;

  @override
  Widget build(BuildContext context) {
    String money(double amount) => NumberFormat.currency(
          locale: 'en_PH',
          symbol: '₱',
          decimalDigits: 2,
        ).format(amount);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            _totalRow('Subtotal', money(subtotal)),
            _totalRow('Delivery fee', money(deliveryFee)),
            _totalRow('Discount', '-${money(discount)}'),
            const Divider(),
            _totalRow('Total', money(total), emphasize: true),
          ],
        ),
      ),
    );
  }

  Widget _totalRow(String label, String value, {bool emphasize = false}) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            value,
            style: emphasize ? AppText.price : null,
          ),
        ],
      );
}

class _StaggeredEntrance extends StatefulWidget {
  const _StaggeredEntrance({
    required this.child,
    this.delayMs = 0,
  });

  final Widget child;
  final int delayMs;

  @override
  State<_StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<_StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    const animMs = 300;
    final totalMs = widget.delayMs + animMs;
    final startFraction = totalMs == 0 ? 0.0 : widget.delayMs / totalMs;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Interval(startFraction, 1.0, curve: Curves.easeOut),
    );
    _opacity = curved;
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.04),
      end: Offset.zero,
    ).animate(curved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

class _MenuPaginationBar extends StatelessWidget {
  const _MenuPaginationBar({
    required this.currentPage,
    required this.totalPages,
    required this.startItem,
    required this.endItem,
    required this.totalItems,
    required this.onPageChanged,
  });

  final int currentPage;
  final int totalPages;
  final int startItem;
  final int endItem;
  final int totalItems;
  final ValueChanged<int> onPageChanged;

  List<int?> _pageTokens() {
    if (totalPages <= 7) {
      return List<int?>.generate(totalPages, (i) => i + 1);
    }
    final tokens = <int?>[1];
    if (currentPage > 3) tokens.add(null);
    final windowStart = math.max(2, currentPage - 1);
    final windowEnd = math.min(totalPages - 1, currentPage + 1);
    for (var p = windowStart; p <= windowEnd; p++) {
      tokens.add(p);
    }
    if (currentPage < totalPages - 2) tokens.add(null);
    tokens.add(totalPages);
    return tokens;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = _pageTokens();
    final canPrev = currentPage > 1;
    final canNext = currentPage < totalPages;

    return Semantics(
      container: true,
      label: 'Menu pagination, page $currentPage of $totalPages',
      child: Column(
        children: [
          Text(
            'Showing $startItem–$endItem of $totalItems treats',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              _PaginationIconButton(
                tooltip: 'Previous page',
                icon: Icons.chevron_left_rounded,
                onPressed: canPrev ? () => onPageChanged(currentPage - 1) : null,
              ),
              for (final token in tokens)
                if (token == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '…',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.muted,
                          ),
                    ),
                  )
                else
                  _PaginationNumberButton(
                    page: token,
                    selected: token == currentPage,
                    onPressed: () => onPageChanged(token),
                  ),
              _PaginationIconButton(
                tooltip: 'Next page',
                icon: Icons.chevron_right_rounded,
                onPressed: canNext ? () => onPageChanged(currentPage + 1) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaginationIconButton extends StatelessWidget {
  const _PaginationIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        child: Material(
          color: AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
            side: BorderSide(
              color: AppColors.accent.withValues(alpha: enabled ? 0.28 : 0.12),
            ),
          ),
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(
                icon,
                size: 20,
                color: enabled
                    ? AppColors.text
                    : AppColors.muted.withValues(alpha: 0.45),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PaginationNumberButton extends StatelessWidget {
  const _PaginationNumberButton({
    required this.page,
    required this.selected,
    required this.onPressed,
  });

  final int page;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Page $page',
      child: Material(
        color: selected ? AppColors.accent : AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: BorderSide(
            color: selected
                ? AppColors.accent
                : AppColors.accent.withValues(alpha: 0.28),
          ),
        ),
        child: InkWell(
          onTap: selected ? null : onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Text(
                '$page',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: selected ? Colors.white : AppColors.text,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
