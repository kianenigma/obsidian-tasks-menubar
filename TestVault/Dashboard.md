# Dashboard

## Overdue

```tasks
not done
due before today
sort by due
```

## Today

```tasks
not done
due on today
sort by priority
```

## Next up

```tasks
not done
due after today
sort by due
limit 5
```

## High priority, by file

```tasks
not done
priority is above medium
group by filename
```

## Work tag

```tasks
not done
tag includes #work
group by function task.file.path
```

## No date

```tasks
not done
no due date
path does not include Archive
sort by description
```

## Unsupported on purpose

```tasks
not done
(due before tomorrow) OR (priority is highest)
due in next week
description regex matches /meeting/i
filter by function task.urgency > 10
```
