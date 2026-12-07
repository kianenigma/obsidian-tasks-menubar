# Advanced

Queries the old Swift engine couldn't run.

## Overdue or highest priority

```tasks
not done
(due before today) OR (priority is highest)
sort by due
```

## Due next week

```tasks
not done
due next week
sort by due
```

## Regex

```tasks
not done
description regex matches /review|sync|plumber/i
```

## Not a home task, by urgency

```tasks
not done
NOT (tag includes #home)
has due date
limit 4
```

## Happens this month, grouped by happens date

```tasks
not done
happens this month
group by happens
```

## Typo, so the query is invalid

```tasks
not done
dew before tomorrow
```
