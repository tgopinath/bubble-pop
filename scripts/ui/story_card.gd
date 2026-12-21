class_name StoryCard
extends RefCounted
## Story cards between chapters (see Story): a portrait of the chapter's
## friend, the season and a few lines of the tale.


## Opening card for a chapter (chapter 0 also tells the prologue).
static func intro(parent: Node, ch: int) -> Modal:
	var s := Story.season_of(ch)
	var m := Modal.open(parent, "Chapter %d" % (ch + 1))
	m.add_text("%s  ·  %s" % [s["name"], s["en"]], 26, UI.MUTED)
	m.box.add_child(FriendPortrait.make(ch, true))
	if ch == 0:
		m.add_text(Story.prologue(), 25, UI.TEXT)
	m.add_text(Story.chapter_intro(ch), 25, UI.TEXT)
	m.add_button("Let's go!", UI.GREEN, m.close, "play")
	return m


## Closing card when a chapter's friend has been freed.
static func outro(parent: Node, ch: int, total: int) -> Modal:
	var m := Modal.open(parent, "%s is free!" % str(Story.friend(ch)["name"]))
	m.box.add_child(FriendPortrait.make(ch, false))
	m.add_text(Story.chapter_outro(ch, total), 25, UI.TEXT)
	m.add_button("Hooray!", UI.GREEN, m.close, "star")
	return m
