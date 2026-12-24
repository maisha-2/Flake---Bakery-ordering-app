import 'package:flutter_test/flutter_test.dart';
import 'package:lab_exercise_5/main.dart';

Product _product(String id, double price) => Product(
      id: id,
      name: 'Product $id',
      description: '',
      price: price,
      imageUrl: '',
      category: 'Sweet',
    );

void main() {
  final cart = CartManager();

  // CartManager is a singleton, so start every test with an empty cart.
  setUp(cart.clearCart);

  test('adding the same product twice combines the quantities', () {
    final donut = _product('donut', 0.5);
    cart.addToCart(donut, 1);
    cart.addToCart(donut, 2);

    expect(cart.cartItems, hasLength(1));
    expect(cart.itemCount, 3);
  });

  test('total price adds up price times quantity', () {
    cart.addToCart(_product('donut', 0.5), 2);
    cart.addToCart(_product('latte', 1.25), 1);

    expect(cart.totalPrice, closeTo(2.25, 0.001));
  });

  test('setting the quantity to zero removes the item', () {
    cart.addToCart(_product('donut', 0.5), 2);
    cart.updateQuantity('donut', 0);

    expect(cart.cartItems, isEmpty);
  });

  test('removeItem removes only the chosen product', () {
    cart.addToCart(_product('donut', 0.5), 1);
    cart.addToCart(_product('latte', 1.25), 1);
    cart.removeItem('donut');

    expect(cart.cartItems.single.productId, 'latte');
  });
}
