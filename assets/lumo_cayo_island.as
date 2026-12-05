// Lumo: frame script of the island radar clip (h4_fake_islandx) in
// stream/day/gfx/int3232302352.gfx. Cayo's picture comes from the editable YTD
// stream/cayo/day/lumo_cayo.ytd. Lua keeps that dictionary loaded and, at night,
// points it at stream/cayo/night/lumo_cayo_n.ytd with AddReplaceTexture, the
// same way the mainland tiles switch. The artwork embedded underneath only
// shows if the YTD cannot load.
// Clip units are metres; the canvas is the stock sea layer's 1991 x 1995 area.
var LUMO_URL = "img://lumo_cayo/lumo_cayo";
var lumoHolder = this.createEmptyMovieClip("lumo_cayo", 300);
lumoHolder._x = -995;
lumoHolder._y = -997.35;
var lumoImage = lumoHolder.createEmptyMovieClip("image", 1);
var lumoLoader = new MovieClipLoader();
var lumoListener = new Object();
lumoListener.owner = this;
lumoListener.onLoadInit = function(clip)
{
   clip._width = 1991;
   clip._height = 1995;
   this.owner.lumoRetry = 0;
};
lumoListener.onLoadError = function(clip)
{
   // Dictionary not resident yet: try again in about a second.
   this.owner.lumoRetry = 60;
};
lumoLoader.addListener(lumoListener);
lumoLoader.loadClip(LUMO_URL,lumoImage);
this.onEnterFrame = function()
{
   if(this.lumoRetry > 0)
   {
      this.lumoRetry--;
      if(this.lumoRetry == 0)
      {
         lumoLoader.loadClip(LUMO_URL,lumoImage);
      }
   }
};
