import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../features/auth/auth_controller.dart';
import '../services/bakery_service.dart';
import '../theme/theme.dart';
import '../widgets/gradient_button.dart';
import '../widgets/status_pill.dart';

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
  final Map<String, _StoreProduct> _customBoxProducts = {};
  final Map<String, List<String>> _customBoxFlavors = {};

  String _selectedCategory = 'All Treats';
  String _activeSection = 'Home';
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

  List<String> get _categoryOptions => [
        'All Treats',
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
          product.category.toLowerCase() == _selectedCategory.toLowerCase();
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
    _loadRemoteMenu();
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
    setState(() {
      final nextQuantity = (_cart[productId] ?? 0) + change;
      if (nextQuantity <= 0) {
        _cart.remove(productId);
      } else {
        _cart[productId] = nextQuantity;
      }
    });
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
      setState(() => _searchQuery = '');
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
              Text('Choose flavors',
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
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
                setState(() => _cart[id] = (_cart[id] ?? 0) + 1);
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
    final auth = ref.read(authControllerProvider);
    final service = ref.read(bakeryServiceProvider);
    if (!auth.isAuthenticated) {
      _showMessage('Sign in before placing your order.');
      if (mounted) context.push('/login?redirect=%2F');
      return;
    }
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

    final placedOrder = await showDialog<bool>(
      context: context,
      builder: (context) => _CheckoutDialog(
        service: service,
        profile: auth.profile,
        items: items,
        customBoxes: customBoxes,
        onPlaced: () {
          setState(() {
            _cart.clear();
            _customBoxProducts.clear();
            _customBoxFlavors.clear();
          });
        },
      ),
    );
    if (placedOrder == true && mounted) {
      _showMessage(
          'Your order is in! You can follow its progress in My Orders.');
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
      appBar: AppBar(
        titleSpacing: showWideNavigation ? 20 : 0,
        title: Row(
          children: [
            GestureDetector(
              onTap: _scrollToTop,
              child: Image.asset('assets/images/logo.png',
                  height: 42, fit: BoxFit.contain),
            ),
            if (showWideNavigation) ...[
              const SizedBox(width: 12),
              Expanded(
                child: _NavigationLinks(
                  onHome: _scrollToTop,
                  onMenu: () => _scrollTo(_menuKey, section: 'Menu'),
                  onBox: () => _scrollTo(_boxKey, section: 'Bakery Box'),
                  onStory: () => _scrollTo(_storyKey, section: 'Our Story'),
                  activeSection: _activeSection,
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: _searchOpen ? 'Close search' : 'Search treats',
            onPressed: _openSearch,
            icon: Icon(_searchOpen ? Icons.close : Icons.search),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: IconButton(
              tooltip: 'Open cart',
              onPressed: _openCart,
              icon: Badge(
                isLabelVisible: _cartCount > 0,
                label: Text('$_cartCount'),
                backgroundColor: AppColors.accentDark,
                textColor: AppColors.gold,
                child: const Icon(Icons.shopping_bag_outlined),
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
                      const PopupMenuItem(
                        value: 'logout',
                        child: Text('Sign Out'),
                      ),
                    ],
                    child: Chip(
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
      body: SingleChildScrollView(
        controller: _scrollController,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: width < 600 ? 16 : 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_searchOpen) _buildSearchField(),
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
            if (!auth.isAuthenticated)
              _DrawerLink(
                label: 'Login / Sign Up',
                onTap: () => context.push('/login'),
              )
            else ...[
              if (auth.isCustomer)
                _DrawerLink(
                  label: 'My Orders',
                  onTap: () => context.push('/orders'),
                ),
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
        autofocus: !kIsWeb,
        onChanged: (value) => setState(() => _searchQuery = value),
        decoration: InputDecoration(
          hintText: 'Search cookies, rolls, muffins...',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: IconButton(
            tooltip: 'Clear search',
            onPressed: () {
              _searchController.clear();
              setState(() => _searchQuery = '');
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
      decoration: const BoxDecoration(
        gradient: AppGradients.hero,
        borderRadius: AppRadius.modalAll,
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
    final headlineSize = isDesktop ? 45.0 : 35.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.card.withValues(alpha: 0.78),
            borderRadius: AppRadius.pill,
          ),
          child: Text(
            '✨ Baked Fresh Daily  •  Small-Batch Artisan Treats',
            style: AppText.tag.copyWith(fontSize: 11.5, letterSpacing: 0),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text.rich(
          TextSpan(
            style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontSize: headlineSize,
                  height: 1.12,
                ),
            children: const [
              TextSpan(text: 'Handcrafted Treats,\n'),
              TextSpan(
                text: 'Worth Every Bite',
                style: TextStyle(
                  color: AppColors.accent,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Premium cookies, gooey cinnamon rolls, fluffy muffins, and rich cheesecakes — baked fresh to order and delivered straight to your door.',
          style: AppText.muted.copyWith(fontSize: 14.5),
        ),
        const SizedBox(height: AppSpacing.xl),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            GradientButton(
              icon: Icons.arrow_downward_rounded,
              onPressed: () => _scrollTo(_menuKey, section: 'Menu'),
              child: const Text('Order Now'),
            ),
            OutlinedButton(
              onPressed: () => _scrollTo(_boxKey, section: 'Bakery Box'),
              child: const Text('Build Your Own Box'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        const Wrap(
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.sm,
          children: [
            _TrustItem(icon: Icons.star_rounded, label: '4.9 Customer Rating'),
            _TrustItem(icon: Icons.bakery_dining, label: 'Freshly Baked Daily'),
            _TrustItem(
                icon: Icons.delivery_dining, label: 'Same-Day Local Delivery'),
          ],
        ),
      ],
    );
  }

  Widget _buildHeroImage() {
    return ClipRRect(
      borderRadius: AppRadius.modalAll,
      child: SizedBox(
        height: 390,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset('assets/images/hero.jpg', fit: BoxFit.cover),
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
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categoryOptions.length,
              separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, index) {
                final category = _categoryOptions[index];
                final label = category == 'All Treats'
                    ? category
                    : '${_categoryEmoji(category)} $category';
                return ChoiceChip(
                  label: Text(label),
                  selected: _selectedCategory == category,
                  onSelected: (_) =>
                      setState(() => _selectedCategory = category),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          if (_menuLoading)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.xxl),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_menuError != null)
            Padding(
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
          else if (_visibleProducts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
              child: Text(
                _remoteMenuEnabled
                    ? 'Our menu is being refreshed. Please check back soon.'
                    : 'No treats found. Try another search or category.',
                style: AppText.muted,
                textAlign: TextAlign.center,
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _visibleProducts.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: AppSpacing.lg,
                mainAxisSpacing: AppSpacing.lg,
                mainAxisExtent: 400,
              ),
              itemBuilder: (context, index) {
                final product = _visibleProducts[index];
                return _ProductCard(
                  product: product,
                  quantity: _cart[product.id] ?? 0,
                  onAdd: () => _changeQuantity(product.id, 1),
                  onRemove: () => _changeQuantity(product.id, -1),
                );
              },
            ),
        ],
      ),
    );
  }

  String _categoryEmoji(String category) {
    if (category.toLowerCase().contains('cookie')) return '🍪';
    if (category.toLowerCase().contains('roll')) return '🌀';
    if (category.toLowerCase().contains('muffin')) return '🧁';
    if (category.toLowerCase().contains('cheese')) return '🍰';
    return '🥐';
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
          final button = GradientButton(
            icon: Icons.tune_rounded,
            onPressed: _openBoxBuilder,
            child: const Text('Customize Your Box'),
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
            'Real butter, Belgian couverture chocolate, and no preservatives. Just honest, lovely ingredients.',
      ),
      _Feature(
        icon: Icons.local_fire_department_outlined,
        title: 'Baked to Order',
        body:
            'Never sitting on shelves. Each batch is baked fresh so your treats arrive at their very best.',
      ),
      _Feature(
        icon: Icons.card_giftcard_outlined,
        title: 'Gifts Made Personal',
        body:
            'Hand-packed gift and event boxes, finished with a personalized note for someone special.',
      ),
    ];
    return Container(
      key: _storyKey,
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        children: [
          const _SectionHeading(
            title: 'A Little More Love in Every Bite',
            subtitle:
                'Thoughtfully made, warmly shared — that’s the Millie’s Munchies way.',
          ),
          const SizedBox(height: AppSpacing.xl),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth > 800 ? 3 : 1;
              if (columns == 1) {
                return Column(
                  children: [
                    for (var index = 0; index < features.length; index++) ...[
                      _FeatureCard(feature: features[index]),
                      if (index != features.length - 1)
                        const SizedBox(height: AppSpacing.md),
                    ],
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var index = 0; index < features.length; index++) ...[
                    Expanded(child: _FeatureCard(feature: features[index])),
                    if (index != features.length - 1)
                      const SizedBox(width: AppSpacing.lg),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(double width) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: width < 600 ? 24 : 48,
        vertical: AppSpacing.xxl,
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
                    style: AppText.muted.copyWith(fontSize: 13),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  const Row(
                    children: [
                      _SocialButton(
                          icon: Icons.camera_alt_outlined,
                          url: AppConfig.instagramUrl),
                      _SocialButton(
                          icon: Icons.facebook_rounded,
                          url: AppConfig.facebookUrl),
                      _SocialButton(
                          icon: Icons.music_note_rounded,
                          url: AppConfig.tiktokUrl),
                    ],
                  ),
                ],
              );
              final links = _FooterColumn(
                title: 'Quick Links',
                children: [
                  _FooterLink(
                      'Menu', () => _scrollTo(_menuKey, section: 'Menu')),
                  _FooterLink('Build a Box',
                      () => _scrollTo(_boxKey, section: 'Bakery Box')),
                  _FooterLink(
                    'Order Tracking',
                    () => _showMessage(
                        'Order tracking will be available at checkout.'),
                  ),
                  _FooterLink(
                      'FAQs',
                      () => _showMessage(
                          'Message us and we’ll be happy to help.')),
                ],
              );
              final details = _FooterColumn(
                title: 'Visit & Say Hello',
                children: [
                  const Text('Open daily · 9:00 AM – 6:00 PM'),
                  const Text('Local pickup & same-day delivery'),
                  const Text(AppConfig.phoneDisplay),
                  const Text(AppConfig.email),
                ]
                    .map((child) => Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: DefaultTextStyle(
                            style: AppText.muted.copyWith(fontSize: 12.5),
                            child: child,
                          ),
                        ))
                    .toList(),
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
            style: AppText.muted.copyWith(fontSize: 11.5),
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
    this.tag,
  });

  final String id;
  final String name;
  final String description;
  final String category;
  final double price;
  final String image;
  final String? tag;
}

Widget _productImage(
  String image, {
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
}) {
  if (image.startsWith('http://') || image.startsWith('https://')) {
    return Image.network(
      image,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => Image.asset(
        'assets/images/product_placeholder.jpg',
        width: width,
        height: height,
        fit: fit,
      ),
    );
  }
  return Image.asset(image, width: width, height: height, fit: fit);
}

class _ProductCard extends StatefulWidget {
  const _ProductCard({
    required this.product,
    required this.quantity,
    required this.onAdd,
    required this.onRemove,
  });

  final _StoreProduct product;
  final int quantity;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  State<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<_ProductCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 11,
            child: MouseRegion(
              onEnter: (_) => setState(() => _hovering = true),
              onExit: (_) => setState(() => _hovering = false),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedScale(
                    scale: _hovering ? 1.045 : 1,
                    duration: const Duration(milliseconds: 240),
                    child: _productImage(product.image),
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
                ],
              ),
            ),
          ),
          Expanded(
            flex: 10,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.cardName.copyWith(fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: Text(
                      product.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(fontSize: 11.5),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _StorefrontHomeScreenState._formatMoney(
                              product.price),
                          style: AppText.price.copyWith(fontSize: 16),
                        ),
                      ),
                      if (widget.quantity == 0)
                        GradientButton(
                          small: true,
                          onPressed: widget.onAdd,
                          child: const Text('+ Add'),
                        )
                      else
                        _QuantityStepper(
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
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.pill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepperButton(icon: Icons.remove, onPressed: onRemove),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text('$quantity',
                style: Theme.of(context).textTheme.labelMedium),
          ),
          _StepperButton(icon: Icons.add, onPressed: onAdd),
        ],
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      icon: Icon(icon, size: 16, color: AppColors.accentDark),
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

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({required this.feature});

  final _Feature feature;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(feature.icon, color: AppColors.accent),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(feature.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            Text(feature.body, style: AppText.muted.copyWith(fontSize: 12.5)),
          ],
        ),
      ),
    );
  }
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
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: InkWell(
        onTap: onTap,
        child: Text(label, style: AppText.muted.copyWith(fontSize: 12.5)),
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.icon, required this.url});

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
    return IconButton(
      tooltip: 'Open social page',
      onPressed: _launch,
      icon: Icon(icon, color: AppColors.accent),
    );
  }
}

class _CheckoutDialog extends StatefulWidget {
  const _CheckoutDialog({
    required this.service,
    required this.profile,
    required this.items,
    required this.customBoxes,
    required this.onPlaced,
  });

  final BakeryService service;
  final UserProfile? profile;
  final List<Map<String, dynamic>> items;
  final List<Map<String, dynamic>> customBoxes;
  final VoidCallback onPlaced;

  @override
  State<_CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends State<_CheckoutDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late final TextEditingController _deliveryTime;
  late DateTime _deliveryDate;
  String _paymentMethod = 'Cash on delivery';
  static const _paymentMethods = [
    'Cash on delivery',
    'Cash on pickup',
    'Bank transfer',
  ];
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.profile?.username ?? '');
    _phone = TextEditingController(text: widget.profile?.phone ?? '');
    _address = TextEditingController(text: widget.profile?.address ?? '');
    _deliveryTime = TextEditingController(text: '10:00 AM');
    _deliveryDate = DateTime.now().add(const Duration(days: 2));
    if (_deliveryDate.weekday == DateTime.sunday) {
      _deliveryDate = _deliveryDate.add(const Duration(days: 1));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _deliveryTime.dispose();
    super.dispose();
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
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.service.placeOrder(
        items: widget.items,
        customBoxes: widget.customBoxes,
        customerName: _name.text,
        customerPhone: _phone.text.trim(),
        customerAddress: _address.text.trim(),
        deliveryDate: DateFormat('yyyy-MM-dd').format(_deliveryDate),
        deliveryTime: _deliveryTime.text.trim(),
        paymentMethod: _paymentMethod,
      );
      widget.onPlaced();
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = friendlyServiceError(error);
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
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
                    decoration:
                        const InputDecoration(labelText: 'Mobile number'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _address,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Delivery / pickup address',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _deliveryTime,
                    keyboardType: TextInputType.datetime,
                    decoration: const InputDecoration(
                      labelText: 'Requested delivery time',
                      hintText: 'e.g. 10:00 AM',
                    ),
                    validator: (value) => (value?.trim().isEmpty ?? true)
                        ? 'Please enter a requested delivery time.'
                        : null,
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
                    value: _paymentMethod,
                    decoration: const InputDecoration(
                      labelText: 'Payment method',
                    ),
                    items: _paymentMethods
                        .map((method) => DropdownMenuItem(
                              value: method,
                              child: Text(method),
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
            onPressed: _submitting ? null : _placeOrder,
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
