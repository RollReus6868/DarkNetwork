import { useState, useEffect } from "react";
import { LogIn, Zap } from "lucide-react";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog";

// Shown when a visitor who is not signed in starts a purchase (see useEbookCheckout). Buying as a guest
// comes first: buyers were lost at "log in" (forgotten passwords) with books in their cart.
export default function CheckoutChoiceDialog() {
  const [pending, setPending] = useState(null);

  useEffect(() => {
    const onAsk = (e) => setPending(e.detail);
    window.addEventListener("checkout-choice", onAsk);
    return () => window.removeEventListener("checkout-choice", onAsk);
  }, []);

  const answer = (choice) => {
    pending?.resolve(choice);
    setPending(null);
  };

  return (
    <Dialog open={Boolean(pending)} onOpenChange={(open) => !open && answer(null)}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle className="font-heading text-2xl">How would you like to check out?</DialogTitle>
          <DialogDescription>
            No account needed: pay, and your download page opens right away.
          </DialogDescription>
        </DialogHeader>
        <div className="space-y-3 pt-2">
          <button
            onClick={() => answer("guest")}
            className="btn-gold w-full px-6 py-3.5 rounded uppercase text-sm tracking-wide flex items-center justify-center gap-2"
          >
            <Zap className="w-4 h-4" /> Continue as guest
          </button>
          <button
            onClick={() => answer("login")}
            className="w-full border border-border px-6 py-3.5 rounded uppercase text-sm font-semibold tracking-wide flex items-center justify-center gap-2 hover:border-primary hover:text-primary transition-colors"
          >
            <LogIn className="w-4 h-4" /> Log in or create account
          </button>
          <p className="text-xs text-muted-foreground text-center">
            Guests: save the link of your download page (it is also in your payment receipt). We recommend a free
            account to keep your ebooks in one library; you can also create it after you pay.
          </p>
        </div>
      </DialogContent>
    </Dialog>
  );
}
