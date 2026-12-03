import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import '../widgets/content_container.dart';
import '../widgets/gradient_button.dart';
import '../widgets/status_pill.dart';

/// Phase 2 smoke test: renders every design token so you can compare it side by
/// side with the PHP site. Delete this screen once Phase 4 screens exist.
class ThemePreviewScreen extends StatelessWidget {
  const ThemePreviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Image.asset('assets/images/logo.png', height: 38),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: ContentContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppSpacing.xl),
              Text('Handcrafted Treats', style: t.displaySmall),
              Text(
                'Worth Every Bite',
                style: t.displaySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Premium cookies, cinnamon rolls, muffins and cheesecakes — baked fresh '
                'and delivered to your door.',
                style: AppText.muted,
              ),

              const _Section('Colours'),
              const Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  _Swatch('background', AppColors.background),
                  _Swatch('card', AppColors.card),
                  _Swatch('surface', AppColors.surface),
                  _Swatch('text', AppColors.text),
                  _Swatch('accent', AppColors.accent),
                  _Swatch('accent2', AppColors.accent2),
                  _Swatch('accentDark', AppColors.accentDark),
                  _Swatch('gold', AppColors.gold),
                  _Swatch('danger', AppColors.danger),
                  _Swatch('ok', AppColors.ok),
                ],
              ),

              const _Section('Typography'),
              Text('Heading 2 — Our Menu', style: t.headlineSmall),
              const SizedBox(height: AppSpacing.sm),
              Text('Heading 3 — Cookies', style: t.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              Text('Double Chocolate (per piece)', style: AppText.cardName),
              Text('${_peso}45', style: AppText.price),
              Text('Body text in Poppins — chewy, fudgy, baked fresh.', style: t.bodyLarge),

              const _Section('Buttons'),
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  GradientButton(
                    onPressed: () {},
                    icon: Icons.shopping_cart_outlined,
                    child: const Text('Order Now'),
                  ),
                  GradientButton(onPressed: () {}, small: true, child: const Text('Add')),
                  const GradientButton(onPressed: null, child: Text('Disabled')),
                  OutlinedButton(onPressed: () {}, child: const Text('Build Your Own Box')),
                  ElevatedButton(onPressed: () {}, child: const Text('Save Profile')),
                  TextButton(onPressed: () {}, child: const Text('Continue Shopping')),
                ],
              ),

              const _Section('Form fields'),
              const TextField(
                decoration: InputDecoration(labelText: 'Email or Username'),
              ),
              const SizedBox(height: AppSpacing.md),
              const TextField(
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'Password',
                  errorText: 'Use 10+ characters with upper, lower and a number.',
                ),
              ),

              const _Section('Chips & status'),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(label: const Text('🍪 Cookies'), selected: true, onSelected: (_) {}),
                  ChoiceChip(label: const Text('🧁 Muffins'), selected: false, onSelected: (_) {}),
                  const StatusPill('Pending'),
                  const StatusPill('Processing'),
                  const StatusPill('Completed'),
                ],
              ),

              const _Section('Product card'),
              const SizedBox(width: 260, child: _SampleProductCard()),
            ],
          ),
        ),
      ),
    );
  }
}

const _peso = '₱';

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xxl, bottom: AppSpacing.md),
        child: Text(title.toUpperCase(), style: AppText.sectionLabel),
      );
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.color);
  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: color,
            borderRadius: AppRadius.inputAll,
            border: Border.all(color: AppColors.line),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(name, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// Throwaway card showing radius, border, shadow and image treatment together.
class _SampleProductCard extends StatelessWidget {
  const _SampleProductCard();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadows.sm,
      ),
      child: ClipRRect(
        borderRadius: AppRadius.cardAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Image.asset(
              'assets/images/product_placeholder.jpg',
              height: 180,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Double Chocolate (per piece)', style: AppText.cardName),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'A bold, fudgy cookie packed with dark chocolate chunks.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${_peso}45', style: AppText.price),
                      GradientButton(onPressed: () {}, small: true, child: const Text('Order Now')),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
