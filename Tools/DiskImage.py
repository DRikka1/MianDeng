"""Settings consumed by dmgbuild. Run Tools/package.sh from a clean checkout."""
import os

application = os.path.abspath("dist/眠灯.app")
files = [application]
symlinks = {"Applications": "/Applications"}
icon_locations = {"眠灯.app": (151, 192), "Applications": (489, 192)}
window_rect = ((180, 160), (640, 368))
background = os.path.abspath(".build/obj/Installer.png")
icon = os.path.abspath(".build/obj/MianDeng.icns")
# Adding FinderInfo to a signed app changes the result of strict verification.
# Let Finder decide how to display the extension.
hide_extensions = []
default_view = "icon-view"
icon_size = 110
text_size = 14
format = "UDZO"
filesystem = "HFS+"
show_toolbar = False
show_status_bar = False
show_pathbar = False
show_sidebar = False
show_tab_view = False
arrange_by = None
