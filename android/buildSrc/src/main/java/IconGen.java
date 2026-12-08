import java.awt.Graphics2D;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.File;
import java.nio.file.Files;
import java.util.Base64;
import javax.imageio.ImageIO;

public class IconGen {
    public static void generate(File b64File, File resDir) throws Exception {
        String b64 = new String(Files.readAllBytes(b64File.toPath()), "UTF-8");
        byte[] bytes = Base64.getMimeDecoder().decode(b64);
        BufferedImage master = ImageIO.read(new ByteArrayInputStream(bytes));
        String[] densities = {"mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"};
        int[] sizes = {48, 72, 96, 144, 192};
        for (int i = 0; i < densities.length; i++) {
            int px = sizes[i];
            File dir = new File(resDir, "mipmap-" + densities[i]);
            dir.mkdirs();
            BufferedImage full = new BufferedImage(px, px, BufferedImage.TYPE_INT_ARGB);
            Graphics2D g1 = full.createGraphics();
            g1.drawImage(master, 0, 0, px, px, null);
            g1.dispose();
            ImageIO.write(full, "png", new File(dir, "ic_launcher.png"));
            int fgSize = px * 108 / 48;
            int inner = (int) (fgSize * 0.8);
            int off = (fgSize - inner) / 2;
            BufferedImage fg = new BufferedImage(fgSize, fgSize, BufferedImage.TYPE_INT_ARGB);
            Graphics2D g2 = fg.createGraphics();
            g2.drawImage(master, off, off, inner, inner, null);
            g2.dispose();
            ImageIO.write(fg, "png", new File(dir, "ic_launcher_foreground.png"));
        }
    }
}
