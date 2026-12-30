namespace Heirloom.Art
{
    public static class Soft
    {
        /// <summary>0 before <paramref name="from"/>, 1 after <paramref name="to"/>, and smooth in between, also downwards.</summary>
        public static float Step(float from, float to, float x)
        {
            var t = (x - from) / (to - from);
            if (t <= 0) return 0;
            return t >= 1 ? 1 : t * t * (3 - 2 * t);
        }
    }
}
