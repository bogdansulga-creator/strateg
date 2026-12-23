@tool
class_name GeoVariant
extends Resource

## Один вариант географии карты мира: берег, внутренние воды, леса, горы, реки,
## метки мест и тракты. Варианты собирает скрипт `tools/build_map_variants.gd` и
## кладёт в `data/maps/`: стиль один, география разная.
##
## Все координаты и полигоны заданы долями холста карты (0...1): левый верхний
## угол это 0,0, правый нижний 1,1. Холст 24 x 13.5 дня пути верхом, значит
## 1 день = 1/24 ширины холста (в пикселях холста это 100 px).

## Имя варианта: им подписан список выбора на экране карты.
@export var title: String = "Вариант 1"
## Чем этот вариант отличается от соседних: строка для автора.
@export_multiline var note: String = ""
## Сколько дней пути укладывается в холст карты. У карты мира это 25,4 x 18,4
## дня, у крупной карты земли холст меньше, поэтому день на ней длиннее.
@export var canvas_days: Vector2 = Vector2(25.4, 18.4)

@export_group("Стиль (один на все варианты)")
## Море: заливка всего поля.
@export var sea_color: Color = Color(0.16, 0.24, 0.33, 1.0)
## Суша.
@export var land_color: Color = Color(0.85, 0.79, 0.62, 1.0)
## Береговая линия.
@export var coast_color: Color = Color(0.36, 0.29, 0.18, 1.0)
@export var forest_color: Color = Color(0.27, 0.45, 0.27, 0.9)
@export var forest_edge: Color = Color(0.15, 0.29, 0.15, 1.0)
## Болото: мокрая низина у реки.
@export var marsh_color: Color = Color(0.36, 0.42, 0.30, 0.9)
@export var marsh_edge: Color = Color(0.20, 0.26, 0.17, 1.0)
## Солончак: выбеленная солью низина у гор.
@export var salt_color: Color = Color(0.84, 0.82, 0.74, 0.95)
@export var salt_edge: Color = Color(0.62, 0.60, 0.52, 1.0)
@export var mountain_color: Color = Color(0.47, 0.41, 0.55, 0.95)
@export var mountain_edge: Color = Color(0.27, 0.22, 0.33, 1.0)
@export var mountain_peak: Color = Color(0.33, 0.27, 0.39, 1.0)
## Снег: шапки северных хребтов и снежные поля, где снег лежит круглый год.
@export var snow_color: Color = Color(0.93, 0.95, 0.97, 0.92)
@export var snow_edge: Color = Color(0.70, 0.77, 0.84, 1.0)
@export var river_color: Color = Color(0.26, 0.47, 0.62, 1.0)

@export_group("География")
## Материк и острова: замкнутые полигоны суши.
@export var land: Array[PackedVector2Array] = []
## Внутренние моря и озёра: вода поверх суши.
@export var water: Array[PackedVector2Array] = []
## Леса: крупные цельные массивы.
@export var forests: Array[PackedVector2Array] = []
## Болота: крупные низины у воды.
@export var marshes: Array[PackedVector2Array] = []
## Солончаки: выбеленные солью низины у гор степи.
@export var salt_flats: Array[PackedVector2Array] = []
## Горы: крупные массивы; пики рисуются по их краю.
@export var mountains: Array[PackedVector2Array] = []
## Снег: шапки северных хребтов и снежные поля поверх гор.
@export var snow: Array[PackedVector2Array] = []
## Реки: ломаные от гор к морю.
@export var rivers: Array[PackedVector2Array] = []
## Природные зоны (биомы): по одному полигону на землю, чтобы на карте было
## видно, где тайга, где степь, где сады. Порядок тот же, что у `biome_colors`.
@export var biomes: Array[PackedVector2Array] = []
## Цвет каждой природной зоны: гасится прозрачностью при рисовании.
@export var biome_colors: Array[Color] = []

## Место варианта по имени метки: для трактов, тестов и поиска.
func place_at(wanted: String) -> WorldPlace:
    for place in places:
        if place != null and place.title == wanted:
            return place
    return null


@export_group("Места и тракты")
## Метки: земли с областями, столицы, города, вольные города, храмы, воды.
@export var places: Array[WorldPlace] = []
## Тракты между местами с днями пути.
@export var roads: Array[WorldRoad] = []
