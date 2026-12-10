import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freshmart/blocs/auth/auth_bloc.dart';
import 'package:freshmart/blocs/cart/cart_bloc.dart';
import 'package:freshmart/blocs/product/product_bloc.dart';
import 'package:freshmart/blocs/product/product_event.dart';
import 'package:freshmart/presentation/screens/category/product_list_screen.dart';

void main() {
  testWidgets('ProductListScreen loads for category and search', (WidgetTester tester) async {
    final productBloc = ProductBloc()..add(LoadProductsEvent());
    final authBloc = AuthBloc();
    final cartBloc = CartBloc();

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<ProductBloc>.value(value: productBloc),
          BlocProvider<AuthBloc>.value(value: authBloc),
          BlocProvider<CartBloc>.value(value: cartBloc),
        ],
        child: const MaterialApp(
          home: ProductListScreen(
            initialCategoryId: 'cat_fruits_veg',
            categoryTitle: 'Fruits & Veggies',
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(ProductListScreen), findsOneWidget);
  });
}
