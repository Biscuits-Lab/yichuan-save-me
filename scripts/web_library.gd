extends RefCounted

static func open(mode := "") -> bool:
	if not OS.has_feature("web") or not OS.has_feature("pages_library"):
		return false
	# The Web template keeps its filesystem inside the engine's JS scope.
	# Finish the IndexedDB write before navigating away from that filesystem.
	JavaScriptBridge.eval("""
		window.yichuanOpenWebMode(%s, async () => {
			if (!GodotFS.is_persistent()) return;
			await GodotOS._fs_sync_promise;
			const error = await GodotFS.sync();
			if (error) throw error;
		});
	""" % JSON.stringify(mode))
	return true
