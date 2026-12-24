# trail-scenery Specification Delta

## ADDED Requirements

### Requirement: 崩壁裸露
崩壁路段步道上方與下方的坡面 SHALL 呈現整片裸露的板岩與碎石,MUST NOT 長出樹木與草叢,灌木只能零星出現。範圍外 SHALL 維持原本的植被。

#### Scenario: 走過大崩壁
- **WHEN** 角色走在奇萊南華的大崩壁
- **THEN** 步道上下整片都是岩石與碎石,沒有樹木

#### Scenario: 離開崩壁
- **WHEN** 角色走出崩壁
- **THEN** 路旁恢復森林與草地

### Requirement: 瀑布
奇萊南華 3.25K 與 10.5K 路旁,以及能高瀑布吊橋的上坡側 SHALL 看得到流動的瀑布,前方 MUST NOT 有大樹遮住。

#### Scenario: 站在能高瀑布吊橋上
- **WHEN** 角色走上吊橋並往上坡側看
- **THEN** 看得到兩段瀑布

### Requirement: 高山灌叢
玉山主線風口下方與北峰稜線的步道兩側 SHALL 長滿低矮的圓柏;北峰岔路旁的碎石坡與主峰頂 MUST 維持裸露。

#### Scenario: 走在北峰稜線
- **WHEN** 角色走過八通關岔路往北峰
- **THEN** 步道兩側是濃密的低矮灌叢

### Requirement: 主峰立石
玉山主峰 SHALL 有刻著「玉山主峰」的大石,立在石砌基座上。

#### Scenario: 登頂
- **WHEN** 角色抵達玉山主峰
- **THEN** 看得到立石與上面的字

### Requirement: 塔塔加登山口
塔塔加登山口 SHALL 有石板廣場與刻著「玉山登山口」的大石碑,石碑 MUST NOT 擋住步道。

#### Scenario: 開始登山
- **WHEN** 角色在塔塔加登山口出發
- **THEN** 站在石板廣場上,右前方看得到石碑
