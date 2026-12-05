// Frame script of the radar mask clip (exported "mapMaskSquare") in minimap.gfx.
// "sq" holds Rockstar's original square. "rnd" is an ellipse inscribed in it, so
// the clip keeps exactly the same bounds either way. While _global.lumoRound is
// true (set by LUMO_SET_ROUND) the ellipse masks and the square collapses.
var box = this.sq.getBounds(this);
var cx = (box.xMin + box.xMax) / 2;
var cy = (box.yMin + box.yMax) / 2;
var rx = (box.xMax - box.xMin) / 2;
var ry = (box.yMax - box.yMin) / 2;
var n = 24;
var step = 6.283185307179586 / n;
var k = 1 / Math.cos(step / 2);
var rnd = this.createEmptyMovieClip("rnd",2);
rnd.beginFill(16777215,100);
rnd.moveTo(cx + rx,cy);
var i = 1;
while(i <= n)
{
   var a = i * step;
   var m = a - step / 2;
   rnd.curveTo(cx + rx * k * Math.cos(m),cy + ry * k * Math.sin(m),cx + rx * Math.cos(a),cy + ry * Math.sin(a));
   i++;
}
rnd.endFill();
this.lumoApplied = undefined;
this.onEnterFrame = function()
{
   var round = _global.lumoRound == true;
   if(round != this.lumoApplied)
   {
      this.lumoApplied = round;
      this.sq._xscale = round ? 0 : 100;
      this.rnd._xscale = round ? 100 : 0;
   }
};
this.rnd._xscale = 0;
