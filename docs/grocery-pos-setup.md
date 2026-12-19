# Dokan Manager BD — Grocery POS backend setup

This branch adds the first Supabase/PostgreSQL backend foundation. It does not yet connect the existing HTML dashboard to the database, and it is not ready for live shop transactions.

## 1. Create the Supabase project

1. Create a Supabase project for Dokan Manager BD.
2. Keep the database password private.
3. Open **SQL Editor** in the Supabase dashboard.
4. Run the migration file at `supabase/migrations/202612190001_grocery_pos_schema.sql`.
5. In **Authentication → Users**, create the first shop owner account (or enable the sign-up flow you intend to use).
6. Sign in as that user from the future app, then create a row in `public.shops` with that user's UUID as `owner_id`. The migration automatically adds the owner to `shop_members`.

## 2. Tables included

- profiles, shops, shop_members
- categories, products, customers
- sales, sale_items, sale_payments
- stock_movements

All business records carry a shop ID. Row Level Security is enabled and member-scoped policies are included. The checkout database function checks membership, locks product rows, checks stock, creates the invoice and sale lines, deducts inventory, records stock movements and records the payment in one database transaction.

## 3. Checkout function contract

Call the Supabase RPC named `checkout_sale` while signed in:

```js
const { data, error } = await supabase.rpc('checkout_sale', {
  p_shop_id: activeShopId,
  p_items: [
    { product_id: productId, quantity: 2 }
  ],
  p_payment_method: 'cash',
  p_amount_paid: 500,
  p_customer_id: null,
  p_discount: 0
});
if (error) throw error;
```

The function returns invoice number, subtotal, discount, total, paid amount, due amount and payment status. For a credit/partial sale, supply a customer ID. Payment method values: cash, card, bkash, nagad, rocket, other, credit. These values record payment type only; no payment gateway is connected.

## 4. Barcode scanner approach

A common USB HID barcode scanner behaves like a keyboard: focus the barcode input, scan, and the scanner types the barcode followed by Enter. The POS frontend should query `products` by both `shop_id` and `barcode`, add/increment the product in the cart, and show a clear "not found" state. Configure the scanner's suffix as Enter if needed. Confirm compatibility with the scanner vendor; Bluetooth scanners may require pairing.

Barcodes identify products; they do not create product records automatically. Add each product's barcode to inventory first. For unpackaged produce or shop-made goods, print and attach internal barcode labels.

## 5. Hardware for the first grocery counter

- Windows desktop or laptop with current Chrome/Edge
- USB 1D barcode scanner for ordinary EAN/UPC product labels; choose 2D if QR scanning is also needed
- 80 mm USB thermal receipt printer and compatible driver
- Thermal paper rolls
- UPS for computer/network equipment
- Optional cash drawer (check printer kick-port compatibility)
- Optional label printer and barcode labels for products without manufacturer barcodes
- Reliable internet/router for this cloud-backed version

A scanner is generally plug-and-play as a keyboard. Receipt printing needs a printer driver and browser print flow; automatic silent printing usually needs a local print bridge or a dedicated POS app and should be a later integration.

## 6. Security and production checklist before live use

- Connect the frontend using the Supabase project URL and anon/publishable key only. Never put the service-role key in browser code or Git.
- Implement sign-in, sign-out, password reset and shop selection.
- Restrict staff operations by role; review policies before onboarding real shops.
- Add product create/update and purchase/stock-receiving workflows with audit movements.
- Add refunds/returns and void controls; do not delete completed sales.
- Add receipt templates and tested printer support.
- Add backup/restore procedures and test them.
- Test concurrent checkout, insufficient stock, partial payments, customer credit and RLS using separate shop accounts.
- Review applicable Bangladesh VAT/tax and receipt requirements with a qualified local accountant.


## 7. Use the new POS page

The branch includes `pos.html` and `pos.js`. Vite is configured to build it as a second page, available at `/pos.html` after deployment. The dashboard also has an **Open Grocery POS** link.

1. Apply migration `202612190001_grocery_pos_schema.sql`.
2. Apply migration `202612190002_staff_role_permissions.sql`.
3. Create an Auth user in Supabase.
4. Create the shop row in `public.shops` with that Auth user's UUID as `owner_id`. The database trigger creates the owner membership.
5. Open `/pos.html`, enter the Supabase project URL and public anon/publishable key, and sign in.
6. Add products and their barcodes to `public.products` (or build the owner/manager inventory UI next). Cashiers can read products and customers and perform checkout; only owners/managers can change the product catalog under the second migration.
7. Connect a USB HID scanner, click the barcode/search box, and scan. Test with one known product barcode.
8. Connect and install the 80mm printer's Windows driver. After a sale, choose **Print last receipt** and select the thermal printer in the browser print dialog. Set paper width to 80mm (receipt content uses a 72mm printable width where supported).

The POS stores the public Supabase URL/key in that browser's local storage. This key is intended to be public and relies on RLS for protection. Never use a service-role key in the page.

## 8. Hardware limitations in this first release

- USB keyboard-wedge scanners are supported by the barcode input; scanner configuration may need an Enter suffix.
- Receipt printing uses the browser's print dialog. Silent printing is not implemented.
- A cash drawer does not automatically open from ordinary browser printing. Use a printer with a compatible cash-drawer kick port and a tested ESC/POS local print bridge/native POS integration before enabling automatic drawer opening.
- No real bKash/Nagad/Rocket gateway is connected; those options only record the payment method.

## 9. Not production-ready yet

The POS page is an integration starter, not a certified/fully tested POS. The existing dashboard inventory and admin page still use localStorage/demo data. The POS page requires the two SQL migrations and an existing Supabase shop membership. Test in a separate test shop before using real sales. The current SQL checkout function should be reviewed and tested for duplicate product IDs in one RPC payload before production. Backups, password reset, cashier account provisioning UI, refunds/returns, audit review and a full security review remain outstanding.

## Current status

The grocery POS page and role-policy migration are now present on the development branch. The page has not been tested against a live Supabase project or physical printer. Do not use it for real customer data or live financial records until database migrations, frontend authentication, hardware tests, backup/restore, and security review are complete.
