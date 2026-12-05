// Root frame script of stream/day/gfx/minimap.gfx (Rockstar's line first, then Lumo).
var TIMELINE = new com.rockstargames.gtav.minimap.MINIMAP(this);
// Lumo: map tiles follow a round radar natively, but interior maps and blips
// (Cayo Perico, MLO radars) are clipped by the radar's mapMaskSquare clip, so they
// showed as a square inside a round radar. lumo-postalmap calls this with true
// while the radar is round; the mapMaskSquare clip (assets/lumo_minimap_mask.as)
// then masks with an ellipse instead. The pause and big-map masks are separate
// clips and stay square.
TIMELINE.LUMO_SET_ROUND = function(isRound)
{
   _global.lumoRound = isRound == true;
};
stop();
