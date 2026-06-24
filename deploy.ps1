<#
.SYNOPSIS
    Azure DDoS IP Protection を監視するカスタムポリシーを定義・割り当てするスクリプト。

.DESCRIPTION
    Standard SKU の Public IP に対して DDoS IP Protection（ddosSettings.protectionMode = "Enabled"）が
    有効かどうかを監査するカスタムポリシーをデプロイします。
    組み込みポリシーには IP Protection を監査するものが存在しないため、カスタムポリシーを使用します。

.PARAMETER SubscriptionId
    ポリシーを定義・割り当てするサブスクリプション ID。

.PARAMETER Effect
    ポリシーの効果。Audit / Deny / Disabled のいずれか。既定は Audit。

.PARAMETER ManagementGroupId
    （任意）管理グループ単位で定義・割り当てる場合に指定。指定するとサブスクリプションより優先されます。

.EXAMPLE
    ./deploy.ps1 -SubscriptionId "00000000-0000-0000-0000-000000000000"

.EXAMPLE
    ./deploy.ps1 -SubscriptionId "00000000-0000-0000-0000-000000000000" -Effect Deny
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SubscriptionId,

    [Parameter(Mandatory = $false)]
    [ValidateSet('Audit', 'Deny', 'Disabled')]
    [string]$Effect = 'Audit',

    [Parameter(Mandatory = $false)]
    [string]$ManagementGroupId
)

$ErrorActionPreference = 'Stop'

# 必要モジュールの確認
if (-not (Get-Module -ListAvailable -Name Az.Resources)) {
    throw "Az.Resources モジュールが見つかりません。'Install-Module Az.Resources' を実行してください。"
}

# サインインの確認
$context = Get-AzContext
if (-not $context) {
    Write-Host "Azure にサインインしています..." -ForegroundColor Cyan
    Connect-AzAccount | Out-Null
}

Set-AzContext -SubscriptionId $SubscriptionId | Out-Null

$definitionName = 'audit-ddos-ip-protection'
$displayName    = '[Custom] Audit DDoS IP Protection on Public IPs'
$policyFile     = Join-Path $PSScriptRoot 'policy\auditDdosIpProtection.policy.json'

if (-not (Test-Path $policyFile)) {
    throw "ポリシー定義ファイルが見つかりません: $policyFile"
}

# ポリシー定義 JSON から properties を取得
$policyJson  = Get-Content -Path $policyFile -Raw | ConvertFrom-Json
$ruleJson    = $policyJson.properties.policyRule    | ConvertTo-Json -Depth 30
$paramJson   = $policyJson.properties.parameters    | ConvertTo-Json -Depth 30
$metadataJson = $policyJson.properties.metadata     | ConvertTo-Json -Depth 30
$description = $policyJson.properties.description

# スコープ引数を構築（管理グループ優先）
$scopeArgs = @{}
if ($ManagementGroupId) {
    $scopeArgs['ManagementGroupName'] = $ManagementGroupId
}

Write-Host "ポリシー定義を作成/更新しています: $definitionName" -ForegroundColor Cyan
$definition = New-AzPolicyDefinition `
    -Name $definitionName `
    -DisplayName $displayName `
    -Description $description `
    -Policy $ruleJson `
    -Parameter $paramJson `
    -Metadata $metadataJson `
    -Mode 'Indexed' `
    @scopeArgs

Write-Host "ポリシー割り当てを作成しています (Effect = $Effect)..." -ForegroundColor Cyan

# 割り当てスコープ
if ($ManagementGroupId) {
    $assignmentScope = "/providers/Microsoft.Management/managementGroups/$ManagementGroupId"
}
else {
    $assignmentScope = "/subscriptions/$SubscriptionId"
}

$assignment = New-AzPolicyAssignment `
    -Name 'ddos-ip-prot-audit' `
    -DisplayName '[Custom] Audit DDoS IP Protection on Public IPs' `
    -PolicyDefinition $definition `
    -Scope $assignmentScope `
    -PolicyParameterObject @{ effect = $Effect }

Write-Host "完了しました。" -ForegroundColor Green
Write-Host "  定義名 : $($definition.Name)"
Write-Host "  割り当て: $($assignment.Name)"
Write-Host "  スコープ: $assignmentScope"
Write-Host ""
Write-Host "コンプライアンス評価は数分～最大30分ほどで反映されます。" -ForegroundColor Yellow
Write-Host "手動でスキャンを開始するには次を実行します:" -ForegroundColor Yellow
Write-Host "  Start-AzPolicyComplianceScan -ResourceGroupName <RG名>"
