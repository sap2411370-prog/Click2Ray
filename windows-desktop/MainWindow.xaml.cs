using Microsoft.Win32;
using System;
using System.Collections.ObjectModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Text;
using System.Threading.Tasks;
using System.Windows;

namespace Click2Ray.Desktop {
 public partial class MainWindow : Window {
  private readonly ObservableCollection<ServerRow> servers = new ObservableCollection<ServerRow>();
  private Process xray;
  private readonly string runtime = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "runtime");
  private const string Feed1 = "https://raw.githubusercontent.com/0xRadikal/Free-v2ray-Configs/main/top100.txt";
  private const string Feed2 = "https://sub.vlessfo.ru/vlessforu/working_configs.txt";
  public MainWindow() { InitializeComponent(); ServerGrid.ItemsSource = servers; }
  private async void Refresh_Click(object sender, RoutedEventArgs e) {
   RefreshButton.IsEnabled=false; StatusText.Text="در حال دریافت اشتراک‌ها…";
   try { await LoadFeed(Feed1,"Free-v2ray-Configs",0); await LoadFeed(Feed2,"VLESSforU",100); CountText.Text=servers.Count+" سرور"; StatusText.Text="دریافت منابع تمام شد"; }
   catch(Exception ex) { StatusText.Text="خطا در دریافت: "+ex.Message; }
   finally { RefreshButton.IsEnabled=true; }
  }
  private async Task LoadFeed(string url,string group,int limit) {
   using(var http=new HttpClient()) { http.Timeout=TimeSpan.FromSeconds(25); var raw=await http.GetStringAsync(url); var lines=raw.Split(new[]{'\r','\n'},StringSplitOptions.RemoveEmptyEntries).Select(x=>x.Trim()).Where(x=>x.Contains("://")).Distinct().ToList();
    if(lines.Count==1 && !lines[0].StartsWith("http",StringComparison.OrdinalIgnoreCase)) { try { var decoded=Encoding.UTF8.GetString(Convert.FromBase64String(lines[0])); lines=decoded.Split(new[]{'\r','\n'},StringSplitOptions.RemoveEmptyEntries).Where(x=>x.Contains("://")).ToList(); } catch {} }
    if(limit>0) lines=lines.Take(limit).ToList();
    foreach(var line in lines) { var protocol=line.Substring(0,line.IndexOf("://")); var name=Uri.UnescapeDataString(line.Split('#').LastOrDefault()??""); if(String.IsNullOrWhiteSpace(name)) name=protocol.ToUpperInvariant()+" server"; if(!servers.Any(s=>s.Link==line)) servers.Add(new ServerRow{Name=name,Group=group,Protocol=protocol.ToUpperInvariant(),Ping="تست‌نشده",Link=line}); }
   }
  }
  private void Add_Click(object sender,RoutedEventArgs e) { var dlg=new OpenFileDialog{Title="انتخاب فایل کانفیگ یا اشتراک",Filter="Text files|*.txt;*.conf;*.json|All files|*.*"}; if(dlg.ShowDialog()==true) { foreach(var line in File.ReadAllLines(dlg.FileName).Where(x=>x.Contains("://"))) { var p=line.Substring(0,line.IndexOf("://")); servers.Add(new ServerRow{Name=p.ToUpperInvariant()+" · شخصی",Group="کانفیگ‌های شخصی",Protocol=p.ToUpperInvariant(),Ping="تست‌نشده",Link=line}); } CountText.Text=servers.Count+" سرور"; } }
  private void Connect_Click(object sender,RoutedEventArgs e) { if(xray!=null&&!xray.HasExited) { try{xray.Kill();xray.Dispose();}catch{} xray=null; ConnectionState.Text="DISCONNECTED"; ConnectButton.Content="اتصال"; StatusText.Text="فرایند Xray متوقف شد"; return; } var row=ServerGrid.SelectedItem as ServerRow; if(row==null){MessageBox.Show("ابتدا یک سرور انتخاب کنید.");return;} var exe=Path.Combine(runtime,"xray.exe"); if(!File.Exists(exe)){MessageBox.Show("موتور Xray در پوشه runtime موجود نیست. این نسخه پیش‌نمایش رابط کاربری است و هنوز موتور اتصال در بسته نصب قرار نگرفته است.");return;} MessageBox.Show("تبدیل URI انتخاب‌شده به پیکربندی Xray هنوز در مرحله پیاده‌سازی است."); }
  protected override void OnClosed(EventArgs e) { try{if(xray!=null&&!xray.HasExited)xray.Kill();}catch{} base.OnClosed(e); }
 }
 public class ServerRow { public string Name{get;set;} public string Group{get;set;} public string Protocol{get;set;} public string Ping{get;set;} public string Link{get;set;} }
}