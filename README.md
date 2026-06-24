# Azure DDoS IP Protection 監視ポリシー

Standard SKU の Public IP に対して **Azure DDoS IP Protection** が有効になっているかを監査するカスタム Azure Policy です。DDoS IP Protection の適用状況を可視化することを目的としています。

[![Deploy to Azure](https://aka.ms/deploytoazurebutton)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2Fhisashin0728%2FCheck-DefenderCheck-DDosIp%2Fmain%2Fazuredeploy.json)
[![Visualize](https://raw.githubusercontent.com/Azure/azure-quickstart-templates/master/1-CONTRIBUTION-GUIDE/images/visualizebutton.svg?sanitize=true)](https://armviz.io/#/?load=https%3A%2F%2Fraw.githubusercontent.com%2Fhisashin0728%2FCheck-DefenderCheck-DDosIp%2Fmain%2Fazuredeploy.json)

> 上の **Deploy to Azure** ボタンを押すと、Azure Portal が開き、ポリシー定義の作成とサブスクリプションへの割り当てを GUI からまとめて実行できます。サインイン中のテナント／サブスクリプションが対象になります。

## なぜカスタムポリシーなのか

Azure の組み込みポリシーには、DDoS 関連として次のものがありますが、いずれも **Public IP 単位の IP Protection を監査するものではありません**。

| 組み込みポリシー | 対象 | 備考 |
|---|---|---|
| Virtual networks should be protected by Azure DDoS Protection | VNet (Network Protection) | DDoS Protection Plan が紐づく VNet を対象 |
| Azure DDoS Protection should be enabled | VNet (Network Protection) | AuditIfNotExists |
| Public IP addresses should have resource logs enabled for Azure DDoS Protection | Public IP のログ | ログ有効化のみ。保護状態は見ない |

DDoS には 2 つの形態があります。

- **DDoS Network Protection** … VNet 単位。`Microsoft.Network/ddosProtectionPlans` を VNet に紐づける。上記の組み込みポリシーでカバー。
- **DDoS IP Protection** … Public IP 単位。`publicIPAddresses` の `ddosSettings.protectionMode = "Enabled"` で個別に有効化。**組み込みポリシーが存在しない** → 本カスタムポリシーで対応。

## ポリシーが評価する内容

[policy/auditDdosIpProtection.policy.json](policy/auditDdosIpProtection.policy.json)

次の条件をすべて満たす Public IP を **非準拠（または Deny）** とします。

1. リソース種別が `Microsoft.Network/publicIPAddresses`
2. SKU が **Standard**（DDoS IP Protection は Standard SKU でのみサポート。Basic SKU は評価対象外）
3. `ddosSettings.protectionMode` が `Enabled` ではない

### protectionMode の値について

`ddosSettings.protectionMode` は次の 3 値を取ります。

| 値 | 意味 | 本ポリシーでの扱い |
|---|---|---|
| `Enabled` | DDoS IP Protection が有効 | **準拠** |
| `VirtualNetworkInherited` | VNet の Network Protection 設定を継承 | 非準拠（IP Protection としては未適用） |
| `Disabled` | 保護なし | 非準拠 |

> **注意:** `VirtualNetworkInherited` は「VNet 側の DDoS Network Protection を継承する」状態です。Network Protection で保護されている Public IP であっても、本ポリシーは「IP Protection の適用状況」を可視化する目的のため非準拠と表示されます。Network Protection 側の準拠は前述の組み込みポリシーで別途確認してください。

## パラメーター

| 名前 | 既定値 | 説明 |
|---|---|---|
| `effect` | `Audit` | `Audit` / `Deny` / `Disabled` から選択。`Deny` は非準拠な Public IP の作成・更新をブロックします。 |

## デプロイ方法

### 前提（共通）

- 対象スコープに対する `Microsoft.Authorization/policyDefinitions/write` および `policyAssignments/write` 権限（例: リソース ポリシー共同作成者）

### 方法 A: Deploy to Azure ボタン（推奨・最も簡単）

ページ上部の [![Deploy to Azure](https://aka.ms/deploytoazurebutton)](https://portal.azure.com/#create/Microsoft.Template/uri/https%3A%2F%2Fraw.githubusercontent.com%2Fhisashin0728%2FCheck-DefenderCheck-DDosIp%2Fmain%2Fazuredeploy.json) ボタンを押すと Azure Portal のカスタムデプロイ画面が開きます。

1. **サブスクリプション** と **リージョン** を選択します。
2. **Policy Effect** に `Audit`（既定）/ `Deny` / `Disabled` を選択します。
3. **作成** を押すと、ポリシー定義の作成とサブスクリプションへの割り当てが実行されます。

このボタンは [azuredeploy.json](azuredeploy.json)（サブスクリプションスコープの ARM テンプレート）を使用します。Az CLI / PowerShell からも同じテンプレートをデプロイできます。

```powershell
# Azure CLI
az deployment sub create `
  --location japaneast `
  --template-uri "https://raw.githubusercontent.com/hisashin0728/Check-DefenderCheck-DDosIp/main/azuredeploy.json" `
  --parameters policyEffect=Audit
```

```powershell
# Azure PowerShell
New-AzSubscriptionDeployment `
  -Location japaneast `
  -TemplateUri "https://raw.githubusercontent.com/hisashin0728/Check-DefenderCheck-DDosIp/main/azuredeploy.json" `
  -policyEffect Audit
```

### 方法 B: PowerShell スクリプト

#### 前提

- PowerShell + Az モジュール（`Install-Module Az.Resources`）

#### サブスクリプションに割り当てる

```powershell
./deploy.ps1 -SubscriptionId "00000000-0000-0000-0000-000000000000"
```

#### Deny で強制する

```powershell
./deploy.ps1 -SubscriptionId "00000000-0000-0000-0000-000000000000" -Effect Deny
```

#### 管理グループに割り当てる

```powershell
./deploy.ps1 -SubscriptionId "00000000-0000-0000-0000-000000000000" -ManagementGroupId "mg-root"
```

[deploy.ps1](deploy.ps1) はポリシー定義の作成と割り当てをまとめて行います。

## コンプライアンスの確認

割り当て後、評価結果が反映されるまで数分〜最大 30 分ほどかかります。手動でスキャンを開始する場合:

```powershell
Start-AzPolicyComplianceScan -ResourceGroupName "<リソースグループ名>"
```

Azure Portal の **Policy → コンプライアンス** から、非準拠の Public IP を一覧で可視化できます。

## クリーンアップ

```powershell
Remove-AzPolicyAssignment -Name 'ddos-ip-prot-audit' -Scope "/subscriptions/<SubscriptionId>"
Remove-AzPolicyDefinition  -Name 'audit-ddos-ip-protection' -Force
```

## 参考リンク

- [Azure portal を使用して DDoS IP 保護を管理する](https://learn.microsoft.com/azure/ddos-protection/manage-ddos-ip-protection-portal)
- [PowerShell を使用して DDoS IP 保護を管理する](https://learn.microsoft.com/azure/ddos-protection/manage-ddos-protection-powershell-ip)
- [ARM テンプレートで DDoS IP 保護を管理する](https://learn.microsoft.com/azure/ddos-protection/manage-ddos-ip-protection-template)
