using Heirloom.Art;
using UnityEngine;

namespace Heirloom.Game
{
    /// <summary>A handful of small things that fly up and fall: leaves, splinters, chips, dust or drops.</summary>
    public sealed class Burst : MonoBehaviour
    {
        Vector3[] speed;
        float age, life, fall, size, floor;

        public static void Make(string model, Vector3 at, int count, float push = 2.4f, float life = .8f, float fall = 8, float size = 1, float spread = .15f)
        {
            var made = new GameObject("Burst").AddComponent<Burst>();
            made.transform.position = at;
            made.speed = new Vector3[count];
            made.life = life;
            made.fall = fall;
            made.size = size;
            made.floor = at.y - 1.4f;
            for (var i = 0; i < count; i++)
            {
                var way = Random.insideUnitSphere;
                Library.Spawn(model, made.transform, way * spread, Random.value * 360, size).GetComponent<Renderer>().shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
                made.speed[i] = new Vector3(way.x, Mathf.Abs(way.y) * .8f + (fall > 1 ? .5f : .1f), way.z) * push;
            }
        }

        void Update()
        {
            age += Time.deltaTime;
            if (age > life) { Destroy(gameObject); return; }
            var left = 1 - age / life;
            for (var i = 0; i < speed.Length; i++)
            {
                var t = transform.GetChild(i);
                speed[i].y -= fall * Time.deltaTime;
                if (fall < 1) speed[i] *= 1 - 2.5f * Time.deltaTime;
                var p = t.position + speed[i] * Time.deltaTime;
                if (p.y < floor) { p.y = floor; speed[i] = Vector3.zero; }
                t.position = p;
                t.Rotate(speed[i].z * 140 * Time.deltaTime, 160 * Time.deltaTime, speed[i].x * 140 * Time.deltaTime);
                t.localScale = Vector3.one * (size * Mathf.Min(1, left * 2.4f));
            }
        }
    }
}
