include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-wb2api
PKG_VERSION:=2026.11.29.1052
PKG_RELEASE:=1
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=bluemink

include $(INCLUDE_DIR)/package.mk

define Package/luci-app-wb2api
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=WB2API gateway + LuCI admin UI
  DEPENDS:=+curl +jq +busybox
  PKGARCH:=x86_64
endef

define Package/luci-app-wb2api/description
 WorkBuddy-to-OpenAI gateway (wb2api) bundled with its LuCI management
 interface. Installs the static Go binary, init service, config and UI.
endef

# 主程序由 build.sh 预编译为纯静态二进制后放入 files/usr/bin/wb2api；
# 若走 OpenWrt 原生 Go 构建，可在此改用自己的 go-lang 工具链。
define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Compile
	@true
endef

define Package/luci-app-wb2api/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) ./files/usr/bin/wb2api $(1)/usr/bin/wb2api
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/etc/init.d/wb2api $(1)/etc/init.d/wb2api
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/etc/config/wb2api $(1)/etc/config/wb2api
	$(INSTALL_DIR) $(1)/etc/wb2api
	$(INSTALL_CONF) ./files/etc/wb2api/config.json $(1)/etc/wb2api/config.json
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/controller
	$(INSTALL_DATA) ./files/usr/lib/lua/luci/controller/wb2api.lua $(1)/usr/lib/lua/luci/controller/wb2api.lua
	$(INSTALL_DIR) $(1)/usr/share/luci/menu.d
	$(INSTALL_DATA) ./files/usr/share/luci/menu.d/luci-app-wb2api.json $(1)/usr/share/luci/menu.d/luci-app-wb2api.json
	$(INSTALL_DIR) $(1)/usr/share/rpcd/acl.d
	$(INSTALL_DATA) ./files/usr/share/rpcd/acl.d/luci-app-wb2api.json $(1)/usr/share/rpcd/acl.d/luci-app-wb2api.json
	$(INSTALL_DIR) $(1)/www/luci-static/resources/view
	$(INSTALL_DATA) ./files/www/luci-static/resources/view/wb2api.js $(1)/www/luci-static/resources/view/wb2api.js
	$(INSTALL_DATA) ./files/www/luci-static/resources/view/wb2api.png $(1)/www/luci-static/resources/view/wb2api.png
	$(INSTALL_DIR) $(1)/opt/wb2api/data/auths
endef

$(eval $(call BuildPackage,luci-app-wb2api))
