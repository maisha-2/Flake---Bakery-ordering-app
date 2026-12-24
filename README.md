# Flake. 🥐

A bakery ordering app built with **Flutter** and **Cloud Firestore**. Customers browse the menu, fill a cart and place delivery or pickup orders. An admin panel manages the products.

![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-DD2C00?logo=firebase&logoColor=white)

## Features

**Customers**
- Browse the menu live from Firestore, with search and category filters (Drinks, Sweet, Savory)
- View product details, choose a quantity and add to the cart
- Check out with delivery to an address, or pickup at a chosen date and time
- Choose cash or card (the card form is a demo: no payment is taken, and only the last four digits are saved)
- Look up past orders and edit saved addresses

**Admin**
- Add, edit and delete products, choosing from a set of built-in images

## Project structure

| File | Purpose |
| --- | --- |
| `lib/main.dart` | Firebase setup, `Product` and `CartItem` models, `CartManager`, bottom navigation |
| `lib/home_page.dart` | Menu, search and categories |
| `lib/product_detail_page.dart` | Product details and quantity |
| `lib/cart_page.dart` | Cart and totals |
| `lib/checkout_page.dart` | Checkout form and order creation |
| `lib/profile_page.dart` | Choice of customer or admin access |
| `lib/userprofile_page.dart` | Order history and addresses |
| `lib/admin_page.dart` | Product management |

Firestore collections: `products`, `orders`, `users`.

## Run it

You need the Flutter SDK (Dart 3.9.2 or later) and a Firebase project with Firestore enabled and a web app registered.

1. Copy `firebase.env.example.json` to `firebase.env.json` and fill in your web app's settings and an admin password.
2. Start the app:

```bash
flutter pub get
flutter run -d chrome --dart-define-from-file=firebase.env.json
```

For Android, register an Android app (`com.example.lab_exercise_5`) in Firebase, put its `google-services.json` in `android/app/`, and run the same command with your device instead of `chrome`. Other platforms need their own Firebase setup.

Run the tests with `flutter test`.

## Limitations

This is a learning project. The admin password is set at launch but still checked inside the app, and customers are looked up by name and phone number, so neither is real security. A production version would use Firebase Authentication and Firestore security rules.
