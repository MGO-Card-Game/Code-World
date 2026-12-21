using System;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;

namespace Dicebound
{
    internal sealed class View
    {
        public readonly Window Window;
        public readonly Button Primary, Refresh, Repair, Rollback, Update;
        readonly DispatcherTimer timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(108) };

        T Find<T>(string name) where T : FrameworkElement { return (T)Window.FindName(name); }

        public View()
        {
            using (var xaml = Resources.Open("Window.xaml")) Window = (Window)XamlReader.Load(xaml);
            Primary = Find<Button>("Primary");
            Refresh = Find<Button>("Refresh");
            Update = Find<Button>("Update");
            Repair = Find<Button>("Repair");
            Rollback = Find<Button>("Rollback");
            Window.Icon = Load("die.png");
            Find<Image>("Die").Source = Window.Icon;
            Find<Button>("Minimize").Click += delegate { Window.WindowState = WindowState.Minimized; };
            Find<Button>("Close").Click += delegate { Window.Close(); };
            Find<Grid>("Titlebar").MouseLeftButtonDown += delegate(object o, MouseButtonEventArgs e) {
                if (e.ButtonState == MouseButtonState.Pressed) Window.DragMove();
            };
            Window.Closed += delegate { timer.Stop(); };
            var area = SystemParameters.WorkArea;
            double scale = Math.Min(1, Math.Min(area.Width / Window.Width, area.Height / Window.Height));
            if (scale < 1)
            {
                Window.Width *= scale;
                Window.Height *= scale;
                ((Grid)Window.Content).LayoutTransform = new ScaleTransform(scale, scale);
            }
            Scenery();
        }

        static BitmapImage Load(string name)
        {
            using (var stream = Resources.Open(name))
            {
                var image = new BitmapImage();
                image.BeginInit();
                image.CacheOption = BitmapCacheOption.OnLoad;
                image.StreamSource = stream;
                image.EndInit();
                image.Freeze();
                return image;
            }
        }

        static CroppedBitmap Frame(BitmapImage sheet, int i)
        {
            int size = sheet.PixelHeight;
            return new CroppedBitmap(sheet, new Int32Rect(i * size, 0, size, size));
        }

        Image Sprite(BitmapSource image, int x, int y)
        {
            var sprite = new Image { Width = 2 * image.PixelWidth, Height = 2 * image.PixelHeight, Source = image };
            Canvas.SetLeft(sprite, x * 2 - image.PixelWidth);
            Canvas.SetTop(sprite, (y - image.PixelHeight) * 2 - 8);
            Find<Canvas>("Camp").Children.Add(sprite);
            return sprite;
        }

        void Scenery()
        {
            var type = new Typeface(new FontFamily("Microsoft YaHei, SimHei"), FontStyles.Normal,
                FontWeights.Bold, FontStretches.Normal);
            var title = new FormattedText("骰境登峰", System.Globalization.CultureInfo.GetCultureInfo("zh-CN"),
                FlowDirection.LeftToRight, type, 68, Brushes.White, 1.0);
            var shape = title.BuildGeometry(new Point((280 - title.Width) / 2, -6));
            Find<System.Windows.Shapes.Path>("TitleShadow").Data = shape;
            Find<System.Windows.Shapes.Path>("TitleInk").Data = shape;
            Sprite(Load("summit-camp.png"), 240, 270);
            var travelers = Load("camp-travelers.png");
            Sprite(Frame(travelers, 2), 113, 205);
            Sprite(Frame(travelers, 3), 197, 215);
            Sprite(Frame(travelers, 0), 99, 238);
            Sprite(Frame(travelers, 1), 181, 241);
            var fire = Load("campfire.png");
            var frames = new[] { Frame(fire, 0), Frame(fire, 1), Frame(fire, 2), Frame(fire, 3) };
            var flame = Sprite(frames[0], 143, 220);
            int i = 0;
            timer.Tick += delegate { if (Window.WindowState != WindowState.Minimized) flame.Source = frames[++i % 4]; };
            timer.Start();
        }

        public void Notes(Release release)
        {
            Find<TextBlock>("Headline").Text = release == null ? "测试频道" :
                "v" + release.Version + "   /   " + release.Commit.Substring(0, 7);
            Find<TextBlock>("Notes").Text = release == null ? "暂无本地公告" : release.Notes;
        }

        public void Room(RoomHealth room, Release current)
        {
            bool compatible = room != null && current != null && room.Compatible(current);
            Find<Ellipse>("Dot").Fill = room == null ? Brushes.LightSlateGray :
                compatible ? Brushes.MediumAquamarine : Brushes.SandyBrown;
            Find<TextBlock>("Server").Text = room == null ? "未能连接房间服" :
                "房间服在线     " + room.rooms + " 个房间   ·   " + room.players + " 人在线";
            Find<TextBlock>("Compatibility").Text = room == null ? "暂时无法确认联机版本" :
                current == null ? "等待安装游戏" :
                compatible ? "版本匹配，可以联机" : "当前版本与房间服不同，可玩本机双人";
        }

        public void Status(string title, string detail, double fraction = -1)
        {
            Find<TextBlock>("Status").Text = title;
            Find<TextBlock>("Status").ToolTip = title;
            Find<TextBlock>("Detail").Text = detail;
            Find<TextBlock>("Detail").ToolTip = detail;
            var track = Find<Border>("Track");
            track.Visibility = fraction < 0 ? Visibility.Collapsed : Visibility.Visible;
            Find<Border>("Bar").Width = Math.Max(0, track.ActualWidth * fraction);
        }

        public void Buttons(bool busy, bool installed, bool previous, bool hasUpdate)
        {
            Refresh.IsEnabled = !busy;
            Repair.IsEnabled = !busy;
            Rollback.IsEnabled = !busy;
            Primary.IsEnabled = !busy;
            Update.Visibility = !busy && hasUpdate ? Visibility.Visible : Visibility.Collapsed;
            Repair.Visibility = installed ? Visibility.Visible : Visibility.Collapsed;
            Rollback.Visibility = previous ? Visibility.Visible : Visibility.Collapsed;
            Find<TextBlock>("PrimaryLabel").Text = busy ? "正在准备" : installed ? "开始游戏" : "重试安装";
        }
    }
}
