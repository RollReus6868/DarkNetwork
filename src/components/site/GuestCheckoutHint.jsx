import { Link } from "react-router-dom";
import { ShoppingBag } from "lucide-react";
import { getCart } from "@/lib/cart";
import { getPodCart } from "@/lib/podCart";
import { safeReturnTo } from "@/lib/authReturnTo";

// Sign-in pages: tells a buyer they can pay without an account and leads back to what they were buying
// (their cart, else the page they came from). `always` = also when nothing says they are buying.
export default function GuestCheckoutHint({ always = false }) {
  const from = safeReturnTo();
  const hasCart = getCart().length + getPodCart().length > 0;
  const buying = hasCart || /^\/(cart|checkout|books\/|shop\/)/.test(from);
  if (!buying && !always) return null;
  const to = hasCart ? "/cart" : buying ? from : "/books";
  return (
    <div className="mt-6 p-4 rounded-lg border border-primary/40 bg-primary/5 text-sm text-center">
      <p className="text-foreground">Just want to buy? You don&apos;t need an account.</p>
      <Link to={to} className="mt-2 inline-flex items-center justify-center gap-2 text-primary font-semibold hover:underline">
        <ShoppingBag className="w-4 h-4" />
        {hasCart ? "Go to your cart and continue as guest" : buying ? "Go back and continue as guest" : "Browse books and continue as guest"}
      </Link>
    </div>
  );
}
