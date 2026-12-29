import { useState, useEffect } from "react";
import { useToast } from "@/components/ui/use-toast";
import { Switch } from "@/components/ui/switch";
import { ExternalLink, Loader2, Save } from "lucide-react";
import { useSiteSetting, saveSiteSetting } from "@/lib/siteSettings";

// Admin > Cài đặt: site-wide switches (stored in the site_setting table).
export default function SettingsPanel() {
  const { toast } = useToast();
  const current = useSiteSetting("new_badge");
  const [enabled, setEnabled] = useState(current.enabled);
  const [days, setDays] = useState(String(current.days));
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    setEnabled(current.enabled);
    setDays(String(current.days));
  }, [current.enabled, current.days]);

  const dayCount = Math.round(Number(days));
  const validDays = Number.isFinite(dayCount) && dayCount >= 1 && dayCount <= 365;
  const changed = enabled !== current.enabled || dayCount !== current.days;

  const save = async () => {
    if (!validDays) return;
    setSaving(true);
    try {
      await saveSiteSetting("new_badge", { enabled, days: dayCount });
      toast({ title: "Đã lưu cài đặt", description: enabled ? `Nhãn NEW hiện trên sách thêm trong ${dayCount} ngày gần nhất.` : "Đã tắt nhãn NEW trên toàn web." });
    } catch (e) {
      toast({ title: "Không lưu được", description: e.message, variant: "destructive" });
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="max-w-2xl">
      <h2 className="font-heading text-2xl font-bold mb-1">Cài đặt</h2>
      <p className="text-sm text-muted-foreground mb-6">Áp dụng cho toàn bộ web, khách thấy ngay khi tải lại trang.</p>

      <section className="bg-card border border-border rounded p-5">
        <div className="flex items-start justify-between gap-4">
          <div>
            <label htmlFor="new-badge-switch" className="font-semibold">Nhãn NEW trên bìa sách</label>
            <p className="text-sm text-muted-foreground mt-1">Tự hiện trên các ebook mới thêm vào web, ở trang chủ, Books, Shop và Tìm kiếm.</p>
          </div>
          <Switch id="new-badge-switch" checked={enabled} onCheckedChange={setEnabled} aria-label="Bật nhãn NEW" />
        </div>

        <div className={`mt-5 flex flex-wrap items-center gap-3 ${enabled ? "" : "opacity-50"}`}>
          <label htmlFor="new-badge-days" className="text-sm">Sách được coi là mới trong</label>
          <input
            id="new-badge-days"
            type="number"
            min={1}
            max={365}
            disabled={!enabled}
            value={days}
            onChange={(e) => setDays(e.target.value)}
            className="w-20 bg-secondary border border-border rounded px-3 py-2 text-sm focus:outline-none focus:border-primary"
          />
          <span className="text-sm">ngày kể từ lúc thêm</span>
          <span className="ml-auto badge-new" aria-hidden="true">New</span>
        </div>
        {!validDays && <p className="text-xs text-red-400 mt-2">Nhập số ngày từ 1 đến 365.</p>}

        <div className="mt-5 flex justify-end">
          <button
            onClick={save}
            disabled={saving || !current.loaded || !changed || !validDays}
            className="flex items-center gap-2 bg-primary text-primary-foreground px-5 py-2.5 rounded font-semibold text-sm hover:bg-primary/90 disabled:opacity-50"
          >
            {saving ? <Loader2 className="w-4 h-4 animate-spin" /> : <Save className="w-4 h-4" />} Lưu
          </button>
        </div>
      </section>

      <YouTubeLink />
    </div>
  );
}

// "youtube.com/@ten-kenh" or a full address -> "https://www.youtube.com/@ten-kenh"; null = not a YouTube address
function youtubeAddress(text) {
  const raw = text.trim();
  if (!raw) return "";
  try {
    const url = new URL(/^https?:\/\//i.test(raw) ? raw : `https://${raw}`);
    if (!/^(www\.|m\.)?(youtube\.com|youtu\.be)$/i.test(url.hostname) || url.pathname.length < 2) return null;
    return `https://${/youtu\.be$/i.test(url.hostname) ? "youtu.be" : "www.youtube.com"}${url.pathname}${url.search}`;
  } catch {
    return null;
  }
}

// Where the YouTube buttons (footer and home page) lead.
function YouTubeLink() {
  const { toast } = useToast();
  const current = useSiteSetting("social_links");
  const [text, setText] = useState(current.youtube);
  const [saving, setSaving] = useState(false);
  useEffect(() => { setText(current.youtube); }, [current.youtube]);
  const address = youtubeAddress(text);

  const save = async () => {
    setSaving(true);
    try {
      const { loaded: _loaded, ...links } = current;
      await saveSiteSetting("social_links", { ...links, youtube: address });
      toast({ title: "Đã lưu link YouTube", description: address ? "Nút YouTube trên web giờ dẫn về kênh này." : "Đã ẩn nút YouTube trên web." });
    } catch (e) {
      toast({ title: "Không lưu được", description: e.message, variant: "destructive" });
    } finally {
      setSaving(false);
    }
  };

  return (
    <section className="bg-card border border-border rounded p-5 mt-5">
      <label htmlFor="youtube-link" className="font-semibold">Link kênh YouTube</label>
      <p className="text-sm text-muted-foreground mt-1">Nút YouTube ở chân trang và cuối trang chủ dẫn về link này. Để trống thì nút được ẩn.</p>
      <input
        id="youtube-link"
        type="url"
        value={text}
        onChange={(e) => setText(e.target.value)}
        placeholder="https://www.youtube.com/@ten-kenh"
        className="mt-4 w-full bg-secondary border border-border rounded px-3 py-2 text-sm focus:outline-none focus:border-primary"
      />
      {address === null && <p className="text-xs text-red-400 mt-2">Đây không phải link kênh YouTube. Ví dụ đúng: https://www.youtube.com/@ten-kenh</p>}
      <div className="mt-4 flex items-center justify-between gap-3">
        {address ? (
          <a href={address} target="_blank" rel="noopener noreferrer" className="inline-flex items-center gap-1.5 text-sm text-primary hover:underline">
            <ExternalLink className="w-4 h-4" /> Mở thử link
          </a>
        ) : <span />}
        <button
          onClick={save}
          disabled={saving || !current.loaded || address === null || address === current.youtube}
          className="flex items-center gap-2 bg-primary text-primary-foreground px-5 py-2.5 rounded font-semibold text-sm hover:bg-primary/90 disabled:opacity-50"
        >
          {saving ? <Loader2 className="w-4 h-4 animate-spin" /> : <Save className="w-4 h-4" />} Lưu link
        </button>
      </div>
    </section>
  );
}
