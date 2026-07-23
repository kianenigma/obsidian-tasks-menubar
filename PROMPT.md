## PROMPT

this is what you have to deliver. Fan out agents as needed, and make sure everything is well tested.

## App Features

The current prototype supports:

Showing checkboxes under specific headings. This is a good start and shows the broad direction of the goal of this app: Obsidian + Tasks plugin is useful + powerful, but you lack visibility, as you cannot open your obsidian every time to see what you have to do.

### Minor things

- How do you detect if a vault has the task plugin? I am not sure if it is accurate
- When I am typing the path of the file in the widegt, it should show me an auto complete with a list of options of files that match.
- We should have an option to select, per widget, what happens when I click on it:
	- A: it opens obsidian, wit that speicifc file an heading selected.
	- B: It jumpts to our app's add-task page, with that specific file and heading already selected for us.
- We won't have any widgets for adding tasks. Only seeing tasks.
- Our app will just have 3 pages:
	- Vaults + ability to add vaults
		- Per vault, we have options to: 1. Open vault in Obsidian, delete it. No need to navigate the vault. No need to add tasks from this view.
	- Settings
	- Widgets (should have more samples and engaging explanation)
It seems to me like, if in a file there is a bunch of random text, and obsidian base/tasks queries, and then a simple task, we don't pick that up. Fix it.

### Major Things:

Now, to the major thing. We want our widgets to ultimately support two very important things:
1. Obsidian task syntax
2. Obsidian base syntax

As in, Imagine in a file I have a task query, that is leading to 7 tasks being shown. I want those 7 to be shown in my widget.

Same goes for bases, but it is a bit less important.

IMPORTANT: We don't want to re-invent the wheel here. We should be able to use the official obsidian task plugin, which should have a syntax parser somewhere that we can use (it should be JS, can we run it somehow in IOS? Ultimately it must be possible) If we are forced to re-invent the wheel, let me know first, and present all options.

Same goes for bases, Ideally we use some library from the official obsidian repo, that we can use in IOS.


