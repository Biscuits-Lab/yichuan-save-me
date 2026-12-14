#Requires -RunAsAdministrator
# Configure only the portable lobby runtime on one trusted LAN adapter.
[CmdletBinding(SupportsShouldProcess)]
param([int]$InterfaceIndex, [switch]$Remove)

$ErrorActionPreference = 'Stop'
$runtime = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\runtime\pythonw.exe')).Path
$group = 'Yichuan LAN browser lobby'
$rules = @(
    @{ Name='Yichuan-LAN-Lobby-TCP24769'; Protocol='TCP'; LocalPort=24769 },
    @{ Name='Yichuan-LAN-STUN-UDP24769'; Protocol='UDP'; LocalPort=24769 },
    @{ Name='Yichuan-LAN-Discovery-UDP24768'; Protocol='UDP'; LocalPort=24768; Multicast='239.255.74.68' },
    @{ Name='Yichuan-LAN-mDNS-UDP5353'; Protocol='UDP'; LocalPort=5353; Multicast='224.0.0.251' }
)

if ($Remove) {
    Get-NetFirewallRule -Group $group -PolicyStore PersistentStore -ErrorAction SilentlyContinue |
        Where-Object { ($_ | Get-NetFirewallApplicationFilter).Program -eq $runtime } |
        Remove-NetFirewallRule
    return
}

$profiles = @(Get-NetConnectionProfile | Where-Object {
    ($_.NetworkCategory -in 'DomainAuthenticated','Private') -and
    ($_.IPv4Connectivity -ne 'Disconnected') -and
    (-not $InterfaceIndex -or $_.InterfaceIndex -eq $InterfaceIndex)
})
if ($profiles.Count -ne 1) {
    throw 'Select one Domain or Private LAN adapter with -InterfaceIndex.'
}
$adapter = $profiles[0]
$addresses = @(Get-NetIPAddress -InterfaceIndex $adapter.InterfaceIndex -AddressFamily IPv4 -AddressState Preferred |
    Where-Object { -not $_.SkipAsSource -and $_.IPAddress -notlike '169.254.*' })
if ($addresses.Count -ne 1) { throw 'The selected LAN adapter needs one preferred IPv4 address.' }
$address = $addresses[0]
$network = ([ipaddress]$address.IPAddress).GetAddressBytes()
for ($i = 0; $i -lt 4; $i++) {
    $bits = [Math]::Min(8, [Math]::Max(0, [int]$address.PrefixLength - 8 * $i))
    $network[$i] = $network[$i] -band (255 -shl (8 - $bits))
}
$subnet = ($network -join '.') + '/' + $address.PrefixLength
$profile = if ($adapter.NetworkCategory -eq 'DomainAuthenticated') { 'Domain' } else { 'Private' }
$scope = @{
    Program=$runtime; Direction='Inbound'; Action='Allow'; Enabled='True'
    InterfaceAlias=$adapter.InterfaceAlias; Profile=$profile; RemoteAddress=$subnet
}
foreach ($rule in $rules) {
    $name = $rule.Name
    $local = if ($rule.Multicast) { $rule.Multicast } else { $address.IPAddress }
    $existing = Get-NetFirewallRule -Name $name -PolicyStore PersistentStore -ErrorAction SilentlyContinue
    if ($existing -and ($existing | Get-NetFirewallApplicationFilter).Program -ne $runtime) {
        throw "Rule $name belongs to a different program. Check the previous installation."
    }
    if ($existing -and $existing.Group -ne $group) {
        Write-Output "Keeping existing custom rule $name"
        continue
    }
    if ($PSCmdlet.ShouldProcess("$name on $($adapter.InterfaceAlias) from $subnet", 'Allow LAN game traffic')) {
        if ($existing) {
            Set-NetFirewallRule -Name $name @scope -LocalAddress $local -Protocol $rule.Protocol -LocalPort $rule.LocalPort
        } else {
            New-NetFirewallRule -Name $name -DisplayName $name -Group $group @scope -LocalAddress $local -Protocol $rule.Protocol -LocalPort $rule.LocalPort | Out-Null
        }
        Write-Output "$name enabled for $subnet"
    }
}
