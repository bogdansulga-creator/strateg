@tool
class_name Dialogue
extends Resource

## Разговор: список реплик по порядку. Живёт данными в data/dialogues, играется
## окном диалога и смотрится отдельно через экран «Диалоги» из меню.

## Идентификатор: имя файла и будущий прогресс.
@export var id: String = ""
## Название для списка диалогов.
@export var title: String = ""
## Реплики по порядку.
@export var lines: Array[DialogueLine] = []