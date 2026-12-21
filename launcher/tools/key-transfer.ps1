#Requires -Version 7.2
. "$PSScriptRoot/signing.ps1"
if ($env:GITHUB_ACTIONS -or $env:DICEBOUND_SIGNING_KEY) {
    throw '请在本机未设置 DICEBOUND_SIGNING_KEY 的 Windows 会话中操作。'
}
if (!('Dicebound.Tools.PortableKey' -as [type])) {
    Add-Type -Path "$PSScriptRoot/PortableKey.cs"
}

function Open-DiceboundBackup([byte[]]$Data, [securestring]$Password) {
    try { $signer = [Dicebound.Tools.PortableKey]::Open($Data, $Password) }
    catch { throw '备份密码不正确或文件已损坏。未写入密钥。' }
    try { Assert-DiceboundChannelKey $signer }
    catch { $signer.Dispose(); throw }
    return $signer
}

function Read-DiceboundBackupPassword([string]$Path, [switch]$Confirm) {
    Add-Type -AssemblyName PresentationFramework
    $win = [Windows.Markup.XamlReader]::Parse(@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        Title="骰境登峰 · 发布密钥" Width="500" SizeToContent="Height" ResizeMode="NoResize"
        WindowStartupLocation="CenterScreen" FontFamily="Microsoft YaHei UI, Segoe UI"
        Background="#18192C" Foreground="#FFF6E5" Topmost="True">
  <StackPanel Margin="26,22">
    <TextBlock Name="Heading" FontSize="21" FontWeight="Bold" Foreground="#FFD396"/>
    <TextBlock Name="File" FontSize="12" Foreground="#C4C4D8" TextWrapping="Wrap" Margin="0,8,0,18"/>
    <TextBlock Name="Label" FontSize="14" TextWrapping="Wrap"/>
    <PasswordBox Name="First" FontSize="17" Padding="7" Margin="0,8,0,10"/>
    <StackPanel Name="Again">
      <TextBlock FontSize="14">再次输入密码</TextBlock>
      <PasswordBox Name="Second" FontSize="17" Padding="7" Margin="0,8,0,8"/>
      <TextBlock TextWrapping="Wrap" Foreground="#C4C4D8" FontSize="13">请将密码存入密码管理器，并把备份文件另存到其他设备。密码不会上传到 GitHub，丢失后无法用此文件恢复。</TextBlock>
    </StackPanel>
    <TextBlock Name="ErrorText" Foreground="#FFA490" TextWrapping="Wrap" Margin="0,8,0,8"/>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
      <Button IsCancel="True" Width="84" Height="36">取消</Button>
      <Button Name="Submit" Width="128" Height="36" Margin="10,0,0,0" Background="#FFCC84" FontWeight="Bold" IsDefault="True"/>
    </StackPanel>
  </StackPanel>
</Window>
'@)
    $win.FindName('Heading').Text = if ($Confirm) { '创建加密备份' } else { '解锁签名密钥备份' }
    $win.FindName('File').Text = $Path
    $win.FindName('Label').Text = if ($Confirm) { '设置备份密码（至少 12 个字符）' } else { '请输入备份密码' }
    $win.FindName('Submit').Content = if ($Confirm) { '加密备份' } else { '解锁' }
    if (!$Confirm) { $win.FindName('Again').Visibility = 'Collapsed' }
    $first = $win.FindName('First')
    $second = $win.FindName('Second')
    $win.Add_ContentRendered({ [void]$first.Focus() })
    $win.FindName('Submit').Add_Click({
        $a = $first.SecurePassword
        $b = $second.SecurePassword
        try {
            if ($a.Length -lt 12) { $win.FindName('ErrorText').Text = '密码至少需要 12 个字符。'; return }
            if ($Confirm -and ![Dicebound.Tools.PortableKey]::Matches($a,$b)) {
                $win.FindName('ErrorText').Text = '两次输入不一致，请重新确认。'
                $second.Clear()
                return
            }
            $win.DialogResult = $true
        } finally { $a.Dispose(); $b.Dispose() }
    })
    try {
        if (!$win.ShowDialog()) { throw [OperationCanceledException]::new('已取消，未写入文件。') }
        return $first.SecurePassword
    } finally { $first.Clear(); $second.Clear() }
}
